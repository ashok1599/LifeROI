import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../models/known_place.dart';
import '../models/stay_point.dart';
import 'api_gateway_client.dart';
import 'database_service.dart';
import 'firestore_sync_service.dart';

/// Unified Sync Orchestrator: queues offline mutations in SQLite (`sync_queue`)
/// and flushes them to Firestore & the optional API Gateway with retry/backoff
/// and last-write-wins conflict timestamps.
class SyncOrchestrator extends ChangeNotifier {
  SyncOrchestrator._();
  static final SyncOrchestrator instance = SyncOrchestrator._();

  bool _isSyncing = false;
  int _pendingCount = 0;
  DateTime? _lastSyncedAt;
  String? _lastError;

  bool get isSyncing => _isSyncing;
  int get pendingCount => _pendingCount;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  String? get lastError => _lastError;

  Future<void> refreshPendingCount() async {
    try {
      _pendingCount = await DatabaseService.instance.getPendingSyncCount();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> enqueueStay(StayPoint stay, {String action = 'upsert'}) async {
    await DatabaseService.instance.enqueueSyncItem(
      entityType: 'stay',
      entityId: stay.id,
      action: action,
      payload: jsonEncode(stay.toMap()),
      updatedAt: DateTime.now().toUtc(),
    );
    await refreshPendingCount();
    unawaited(flushPending());
  }

  Future<void> enqueueKnownPlace(
    KnownPlace place, {
    String action = 'upsert',
  }) async {
    await DatabaseService.instance.enqueueSyncItem(
      entityType: 'known_place',
      entityId: place.id,
      action: action,
      payload: jsonEncode(place.toMap()),
      updatedAt: DateTime.now().toUtc(),
    );
    await refreshPendingCount();
    unawaited(flushPending());
  }

  /// Flushes pending outbox mutations in order. Safe to call repeatedly.
  Future<int> flushPending() async {
    if (_isSyncing) return 0;
    _isSyncing = true;
    notifyListeners();

    var synced = 0;
    try {
      final items = await DatabaseService.instance.getPendingSyncItems();
      for (final row in items) {
        final id = (row['id'] as num).toInt();
        final retryCount = (row['retry_count'] as num?)?.toInt() ?? 0;
        if (retryCount >= 6) {
          // Drop permanently failing items after 6 attempts to avoid blocking queue.
          await DatabaseService.instance.deleteSyncItem(id);
          continue;
        }

        final entityType = row['entity_type'] as String;
        final payloadStr = row['payload'] as String;
        final map = jsonDecode(payloadStr) as Map<String, dynamic>;

        final ok = await _dispatchItem(entityType, map);
        if (ok) {
          await DatabaseService.instance.deleteSyncItem(id);
          synced++;
        } else {
          await DatabaseService.instance.incrementSyncRetry(id);
          _lastError = 'Sync deferred (offline or backend unreachable)';
          break;
        }
      }

      if (synced > 0) {
        _lastSyncedAt = DateTime.now();
        _lastError = null;
      }
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _isSyncing = false;
      _pendingCount = await DatabaseService.instance.getPendingSyncCount();
      notifyListeners();
    }
    return synced;
  }

  Future<bool> _dispatchItem(
    String entityType,
    Map<String, dynamic> map,
  ) async {
    final firestoreOn = await FirestoreSyncService.instance.isEnabled();
    final gatewayOn = await ApiGatewayClient.instance.isEnabled();
    if (!firestoreOn && !gatewayOn) return true;

    var anySucceeded = false;
    try {
      if (entityType == 'stay') {
        final stay = StayPoint.fromMap(map);
        if (firestoreOn && FirestoreSyncService.instance.isInitialized) {
          await FirestoreSyncService.instance.syncAll(
            stays: [stay],
            legs: const [],
            places: const [],
          );
          anySucceeded = true;
        }
        if (gatewayOn) {
          final gwOk = await ApiGatewayClient.instance.syncAll(
            stays: [stay],
            legs: const [],
            places: const [],
          );
          if (gwOk) anySucceeded = true;
        }
      } else if (entityType == 'known_place') {
        final place = KnownPlace.fromMap(map);
        if (firestoreOn && FirestoreSyncService.instance.isInitialized) {
          await FirestoreSyncService.instance.syncAll(
            stays: const [],
            legs: const [],
            places: [place],
          );
          anySucceeded = true;
        }
        if (gatewayOn) {
          final gwOk = await ApiGatewayClient.instance.syncAll(
            stays: const [],
            legs: const [],
            places: [place],
          );
          if (gwOk) anySucceeded = true;
        }
      }
    } catch (_) {
      return false;
    }

    // If neither backend was initialized/reachable, keep in queue for retry.
    return anySucceeded;
  }
}
