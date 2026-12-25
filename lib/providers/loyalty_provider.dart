import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/loyalty_models.dart';
import '../services/firestore_sync_service.dart';
import '../services/loyalty_engine_service.dart';
import '../services/notification_service.dart';

/// Standalone state provider for the time Merchant Loyalty app.
class LoyaltyProvider extends ChangeNotifier {
  static const String _quietHourPref = 'time_quiet_hour_mins_v1';
  static const String _ownerPinPref = 'time_owner_pin_v1';

  List<BusinessVenue> _venues = [];
  List<CustomerLoyaltyCard> _cards = [];
  List<WinBackCampaign> _campaigns = [];
  List<FeedbackAlert> _feedbackAlerts = [];
  bool _isLoading = false;
  TimeOfDay? _quietHourReminder;
  String _botWhatsAppNumber = '';
  String _ownerPin = '';
  bool _isCashierLocked = false;
  final Map<String, StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>
      _cardListeners = {};

  List<BusinessVenue> get venues => _venues;
  List<CustomerLoyaltyCard> get cards => _cards;
  List<WinBackCampaign> get campaigns => _campaigns;
  List<FeedbackAlert> get feedbackAlerts => _feedbackAlerts;
  bool get isLoading => _isLoading;
  TimeOfDay? get quietHourReminder => _quietHourReminder;
  String get botWhatsAppNumber => _botWhatsAppNumber;
  bool get hasOwnerPin => _ownerPin.isNotEmpty;
  bool get isCashierLocked => _isCashierLocked;

  Future<void> loadAll() async {
    _isLoading = true;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    final quietMins = prefs.getInt(_quietHourPref);
    _quietHourReminder = quietMins != null
        ? TimeOfDay(hour: quietMins ~/ 60, minute: quietMins % 60)
        : null;
    _venues = await LoyaltyEngineService.instance.loadVenues();
    _cards = await LoyaltyEngineService.instance.loadCards();
    _campaigns = await LoyaltyEngineService.instance.loadCampaigns();
    _botWhatsAppNumber =
        await LoyaltyEngineService.instance.getBotWhatsAppNumber();
    _ownerPin = prefs.getString(_ownerPinPref) ?? '';
    _isCashierLocked = _ownerPin.isNotEmpty;
    _isLoading = false;
    notifyListeners();
    unawaited(syncCloudCounters());
  }

  Future<void> setBotWhatsAppNumber(String number) async {
    await LoyaltyEngineService.instance.setBotWhatsAppNumber(number);
    _botWhatsAppNumber =
        await LoyaltyEngineService.instance.getBotWhatsAppNumber();
    notifyListeners();
  }

  Future<void> setOwnerPin(String? pin) async {
    final prefs = await SharedPreferences.getInstance();
    final clean = (pin ?? '').trim();
    if (clean.isEmpty) {
      await prefs.remove(_ownerPinPref);
      _ownerPin = '';
      _isCashierLocked = false;
    } else {
      await prefs.setString(_ownerPinPref, clean);
      _ownerPin = clean;
      _isCashierLocked = false;
    }
    notifyListeners();
  }

  void lockCashierMode() {
    if (_ownerPin.isNotEmpty) {
      _isCashierLocked = true;
      notifyListeners();
    }
  }

  bool verifyOwnerPin(String pin) => pin.trim() == _ownerPin;

  bool unlockWithPin(String pin) {
    if (verifyOwnerPin(pin)) {
      _isCashierLocked = false;
      notifyListeners();
      return true;
    }
    return false;
  }

  String buildOwnerSummaryText(BusinessVenue venue) {
    final stats = analyticsForVenue(venue);
    final now = DateTime.now();
    final todayVisits = _cards
        .where((c) =>
            c.venueId == venue.id &&
            c.lastVisitAt.year == now.year &&
            c.lastVisitAt.month == now.month &&
            c.lastVisitAt.day == now.day)
        .length;
    return '📊 Daily Summary — ${venue.name}\n'
        '• Active guests today: $todayVisits\n'
        '• Total regulars: ${stats.totalCustomers} (${stats.repeatRatePercent}% repeat)\n'
        '• Rewards redeemed: ${stats.totalRedemptions} (₹${stats.estimatedRecoveredInr} recovered)';
  }

  Future<void> syncCloudCounters() async {
    await LoyaltyEngineService.instance.syncFromCloud();
    _venues = await LoyaltyEngineService.instance.loadVenues();
    _cards = await LoyaltyEngineService.instance.loadCards();
    if (_venues.isNotEmpty) {
      _feedbackAlerts =
          await LoyaltyEngineService.instance.loadFeedbackAlerts(_venues.first.id);
    }
    notifyListeners();
    await _attachLiveCardListeners();
  }

  Future<void> _attachLiveCardListeners() async {
    try {
      if (!await FirestoreSyncService.instance.isEnabled() ||
          !await FirestoreSyncService.instance.initialize()) {
        return;
      }
      final activeIds = _venues.map((v) => v.id).toSet();
      final staleIds =
          _cardListeners.keys.where((id) => !activeIds.contains(id)).toList();
      for (final id in staleIds) {
        await _cardListeners.remove(id)?.cancel();
      }
      for (final v in _venues) {
        if (_cardListeners.containsKey(v.id)) continue;
        final sub = FirebaseFirestore.instance
            .collection('loyalty_venues')
            .doc(v.id)
            .collection('cards')
            .snapshots()
            .listen((snap) async {
          final remoteCards = snap.docs
              .map((doc) => CustomerLoyaltyCard.fromJson(doc.data()))
              .toList();
          if (remoteCards.isEmpty) return;
          _cards = await LoyaltyEngineService.instance.mergeRemoteCards(
            remoteCards,
          );
          notifyListeners();
        }, onError: (_) {});
        _cardListeners[v.id] = sub;
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    for (final sub in _cardListeners.values) {
      unawaited(sub.cancel());
    }
    _cardListeners.clear();
    super.dispose();
  }

  Future<void> setQuietHourReminder(TimeOfDay? time) async {
    final prefs = await SharedPreferences.getInstance();
    if (time == null) {
      await prefs.remove(_quietHourPref);
      _quietHourReminder = null;
      await NotificationService.instance.cancelQuietHourReminder();
    } else {
      await prefs.setInt(_quietHourPref, time.hour * 60 + time.minute);
      _quietHourReminder = time;
      await NotificationService.instance.scheduleQuietHourReminder(
        hour: time.hour,
        minute: time.minute,
      );
    }
    notifyListeners();
  }

  Future<({bool ok, String message, BusinessVenue? venue})> joinVenueByCode(
    String venueCode,
  ) async {
    final res = await LoyaltyEngineService.instance.joinVenueByCode(venueCode);
    await loadAll();
    return res;
  }

  Future<BusinessVenue> createVenue({
    required String name,
    required String category,
    int stampsRequired = 5,
    required String rewardTitle,
    int avgTicketInr = 250,
    int winBackDays = 14,
    String winBackOffer = '20% off your next visit',
    String merchantWhatsApp = '',
    String googleReviewUrl = '',
    bool rolloverExtraStamps = true,
  }) async {
    final venue = await LoyaltyEngineService.instance.createVenue(
      name: name,
      category: category,
      stampsRequired: stampsRequired,
      rewardTitle: rewardTitle,
      avgTicketInr: avgTicketInr,
      winBackDays: winBackDays,
      winBackOffer: winBackOffer,
      merchantWhatsApp: merchantWhatsApp,
      googleReviewUrl: googleReviewUrl,
      rolloverExtraStamps: rolloverExtraStamps,
    );
    await loadAll();
    return venue;
  }

  Future<void> deleteVenue(String venueId) async {
    await LoyaltyEngineService.instance.deleteVenue(venueId);
    await loadAll();
  }

  Future<({bool ok, String message, CustomerLoyaltyCard? card})> checkIn({
    required String venueCode,
    required String customerPhone,
    required String customerName,
  }) async {
    final res = await LoyaltyEngineService.instance.checkInByCode(
      venueCode: venueCode,
      customerPhone: customerPhone,
      customerName: customerName,
    );
    await loadAll();
    return res;
  }

  Future<({bool ok, String message, CustomerLoyaltyCard? card})> redeemCode({
    required String venueId,
    required String redeemCode,
  }) async {
    final res = await LoyaltyEngineService.instance.redeemCode(
      venueId: venueId,
      redeemCode: redeemCode,
    );
    await loadAll();
    return res;
  }

  Future<int> runWinBackSweep(BusinessVenue venue) async {
    final sent = await LoyaltyEngineService.instance.runWinBackSweep(
      venue: venue,
    );
    await loadAll();
    return sent;
  }

  Future<int> sendSlowHourBlast({
    required BusinessVenue venue,
    required String offerText,
  }) async {
    final sent = await LoyaltyEngineService.instance.sendSlowHourBlast(
      venue: venue,
      offerText: offerText,
    );
    await loadAll();
    return sent;
  }

  MerchantAnalytics analyticsForVenue(BusinessVenue venue) =>
      LoyaltyEngineService.instance.computeMerchantStats(venue, _cards);

  Future<void> loadDemoData() async {
    final venue = await LoyaltyEngineService.instance.createVenue(
      name: 'Third Wave Coffee',
      category: 'Café',
      stampsRequired: 5,
      rewardTitle: 'Free Filter Coffee',
      avgTicketInr: 280,
      winBackDays: 14,
      winBackOffer: '20% off your next brew',
      merchantWhatsApp: '919876543210',
    );
    final now = DateTime.now();
    await LoyaltyEngineService.instance.checkInByCode(
      venueCode: venue.code,
      customerPhone: '9876543210',
      customerName: 'Riya',
      now: now.subtract(const Duration(days: 16)),
    );
    await LoyaltyEngineService.instance.checkInByCode(
      venueCode: venue.code,
      customerPhone: '9123456789',
      customerName: 'Arjun',
      now: now.subtract(const Duration(days: 2)),
    );
    await LoyaltyEngineService.instance.checkInByCode(
      venueCode: venue.code,
      customerPhone: '9123456789',
      customerName: 'Arjun',
      now: now.subtract(const Duration(days: 1)),
    );
    await loadAll();
  }

  Future<void> clearAllData() async {
    await LoyaltyEngineService.instance.saveVenues(const []);
    await LoyaltyEngineService.instance.saveCards(const []);
    await LoyaltyEngineService.instance.saveCampaigns(const []);
    await loadAll();
  }
}
