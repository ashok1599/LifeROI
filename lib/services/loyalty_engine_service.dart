import 'dart:convert';
import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/loyalty_models.dart';
import 'firestore_sync_service.dart';

/// Local-first Repeat-Visit Engine: QR/code check-in, digital stamp cards,
/// counter code redemption, automated 7/14-day win-back rules, and slow-hour blasts.
class LoyaltyEngineService {
  LoyaltyEngineService._();
  static final LoyaltyEngineService instance = LoyaltyEngineService._();

  static const String _venuesKey = 'loyalty_venues_v1';
  static const String _cardsKey = 'loyalty_cards_v1';
  static const String _campaignsKey = 'loyalty_campaigns_v1';
  static const String _botNumberKey = 'time_bot_whatsapp_number_v1';
  static const String _alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';

  Future<String> getBotWhatsAppNumber() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_botNumberKey) ?? '';
  }

  Future<void> setBotWhatsAppNumber(String raw) async {
    final clean = raw.replaceAll(RegExp(r'[^0-9]'), '');
    final normalized = clean.length == 10 ? '91$clean' : clean;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_botNumberKey, normalized);
  }

  String _randomCode(String prefix, {int length = 6}) {
    final rng = math.Random.secure();
    final body = List.generate(
      length,
      (_) => _alphabet[rng.nextInt(_alphabet.length)],
    ).join();
    return '$prefix-$body';
  }

  Future<List<BusinessVenue>> loadVenues() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_venuesKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(BusinessVenue.fromJson)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveVenues(List<BusinessVenue> venues) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _venuesKey,
      jsonEncode(venues.map((v) => v.toJson()).toList()),
    );
  }

  Future<List<CustomerLoyaltyCard>> loadCards({DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cardsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final ref = now ?? DateTime.now();
      final list = jsonDecode(raw) as List<dynamic>;
      final parsed = list
          .whereType<Map<String, dynamic>>()
          .map(CustomerLoyaltyCard.fromJson)
          .toList();
      var resetAny = false;
      final normalized = parsed.map((c) {
        var next = c;
        if (next.stampsCount > 0 && next.isCycleExpired(ref)) {
          resetAny = true;
          next = next.copyWith(
            stampsCount: 0,
            cycleStartedAt: ref,
            clearActiveOffer: next.isStampReward,
          );
        }
        if (next.activeRedeemCode != null && next.isOfferExpired(ref)) {
          resetAny = true;
          next = next.copyWith(clearActiveOffer: true);
        }
        return next;
      }).toList();
      if (resetAny) {
        await saveCards(normalized);
      }
      return normalized;
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveCards(List<CustomerLoyaltyCard> cards) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _cardsKey,
      jsonEncode(cards.map((c) => c.toJson()).toList()),
    );
  }

  Future<List<WinBackCampaign>> loadCampaigns() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_campaignsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(WinBackCampaign.fromJson)
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveCampaigns(List<WinBackCampaign> campaigns) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _campaignsKey,
      jsonEncode(campaigns.map((c) => c.toJson()).toList()),
    );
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
    final cleanWa = merchantWhatsApp.replaceAll(RegExp(r'[^0-9]'), '');
    final normalizedWa = cleanWa.length == 10 ? '91$cleanWa' : cleanWa;
    final venue = BusinessVenue(
      id: 'ven_${DateTime.now().microsecondsSinceEpoch}_${_randomCode('X', length: 3)}',
      name: name.trim(),
      category: category.trim().isEmpty ? 'Café' : category.trim(),
      code: _randomCode('VEN'),
      stampsRequired: stampsRequired.clamp(2, 12),
      rewardTitle:
          rewardTitle.trim().isEmpty ? 'Free Signature Item' : rewardTitle.trim(),
      avgTicketInr: avgTicketInr.clamp(50, 50000),
      winBackDays: winBackDays.clamp(3, 60),
      winBackOffer: winBackOffer.trim().isEmpty
          ? '20% off your next visit'
          : winBackOffer.trim(),
      merchantWhatsApp: normalizedWa,
      googleReviewUrl: googleReviewUrl.trim(),
      rolloverExtraStamps: rolloverExtraStamps,
      createdAt: DateTime.now(),
    );
    final current = await loadVenues();
    await saveVenues([...current, venue]);
    await _syncVenueToCloud(venue);
    return venue;
  }

  Future<void> _syncVenueToCloud(BusinessVenue venue) async {
    try {
      if (!await FirestoreSyncService.instance.isEnabled() ||
          !FirestoreSyncService.instance.isInitialized) {
        return;
      }
      await FirebaseFirestore.instance
          .collection('loyalty_venues')
          .doc(venue.id)
          .set(venue.toJson(), SetOptions(merge: true));
    } catch (_) {}
  }

  Future<void> _syncCardToCloud(CustomerLoyaltyCard card) async {
    try {
      if (!await FirestoreSyncService.instance.isEnabled() ||
          !FirestoreSyncService.instance.isInitialized) {
        return;
      }
      await FirebaseFirestore.instance
          .collection('loyalty_venues')
          .doc(card.venueId)
          .collection('cards')
          .doc(card.id)
          .set(card.toJson(), SetOptions(merge: true));
    } catch (_) {}
  }

  /// Pulls latest venues & cards from Cloud Firestore for multi-cashier sync.
  Future<void> syncFromCloud() async {
    try {
      if (!await FirestoreSyncService.instance.isEnabled() ||
          !await FirestoreSyncService.instance.initialize()) {
        return;
      }
      final localVenues = await loadVenues();
      if (localVenues.isEmpty) return;

      final mergedCards = <String, CustomerLoyaltyCard>{
        for (final c in await loadCards()) c.id: c,
      };
      for (final v in localVenues) {
        await _syncVenueToCloud(v);
        final snap = await FirebaseFirestore.instance
            .collection('loyalty_venues')
            .doc(v.id)
            .collection('cards')
            .get()
            .timeout(const Duration(seconds: 5));
        for (final doc in snap.docs) {
          final remote = CustomerLoyaltyCard.fromJson(doc.data());
          final local = mergedCards[remote.id];
          if (local == null || remote.totalVisits >= local.totalVisits) {
            mergedCards[remote.id] = remote;
          }
        }
      }
      await saveCards(mergedCards.values.toList());
    } catch (_) {}
  }

  /// Merges real-time Firestore card snapshots into local storage without
  /// overwriting newer local visits.
  Future<List<CustomerLoyaltyCard>> mergeRemoteCards(
    List<CustomerLoyaltyCard> remoteCards,
  ) async {
    final mergedCards = <String, CustomerLoyaltyCard>{
      for (final c in await loadCards()) c.id: c,
    };
    var changed = false;
    for (final remote in remoteCards) {
      final local = mergedCards[remote.id];
      if (local == null || remote.totalVisits > local.totalVisits) {
        mergedCards[remote.id] = remote;
        changed = true;
      }
    }
    final result = mergedCards.values.toList();
    if (changed) {
      await saveCards(result);
    }
    return result;
  }

  /// Allows a second cashier/staff phone to join an existing Firestore venue by its VEN-XXXXXX code.
  Future<({bool ok, String message, BusinessVenue? venue})> joinVenueByCode(
    String venueCode,
  ) async {
    final clean = venueCode.trim().toUpperCase();
    if (clean.isEmpty) {
      return (ok: false, message: 'Enter a Venue Code (VEN-XXXXXX).', venue: null);
    }
    final localVenues = await loadVenues();
    final localMatch =
        localVenues.where((v) => v.code.toUpperCase() == clean).firstOrNull;
    if (localMatch != null) {
      return (ok: true, message: 'Already connected to ${localMatch.name}.', venue: localMatch);
    }
    try {
      if (!await FirestoreSyncService.instance.isEnabled() ||
          !await FirestoreSyncService.instance.initialize()) {
        return (ok: false, message: 'Offline or cloud sync disabled.', venue: null);
      }
      final snap = await FirebaseFirestore.instance
          .collection('loyalty_venues')
          .where('code', isEqualTo: clean)
          .limit(1)
          .get()
          .timeout(const Duration(seconds: 6));
      if (snap.docs.isEmpty) {
        return (ok: false, message: 'No venue found for $clean.', venue: null);
      }
      final venue = BusinessVenue.fromJson(snap.docs.first.data());
      await saveVenues([...localVenues, venue]);
      await syncFromCloud();
      return (ok: true, message: 'Joined ${venue.name}!', venue: venue);
    } catch (_) {
      return (ok: false, message: 'Could not reach Cloud Firestore.', venue: null);
    }
  }

  /// Generates a 6-digit token that rotates every 60 seconds to prevent
  /// customers from screenshotting the merchant's screen QR.
  String generateRotatingToken(String venueCode, {DateTime? now}) {
    final ts = now ?? DateTime.now();
    final bucket = ts.millisecondsSinceEpoch ~/ 60000;
    var hash = 0x811c9dc5;
    for (final unit in '${venueCode.toUpperCase()}:$bucket'.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return (hash % 900000 + 100000).toString();
  }

  /// Builds the `wa.me` check-in URL embedded inside the Counter QR.
  /// Prefers [botNumberOverride] (Central Bot) when set, else venue's number.
  Uri buildWhatsAppCheckInUri(
    BusinessVenue venue, {
    bool dynamicToken = true,
    String botNumberOverride = '',
    DateTime? now,
  }) {
    final tokenPart = dynamicToken
        ? ' · Token: ${generateRotatingToken(venue.code, now: now)}'
        : '';
    final msg =
        'Check-in at ${venue.name} (${venue.code}$tokenPart)';
    final targetPhone = botNumberOverride.trim().isNotEmpty
        ? botNumberOverride.trim()
        : venue.merchantWhatsApp;
    final path = targetPhone.isNotEmpty ? '/$targetPhone' : '/';
    return Uri.https('wa.me', path, {'text': msg});
  }

  /// Builds a WhatsApp confirmation message for a cashier to send after `+1 Stamp`.
  static String buildStampConfirmationMessage(
    BusinessVenue venue,
    CustomerLoyaltyCard card,
  ) {
    if (card.hasActiveOffer) {
      return '🎉 Congrats ${card.customerName}! You unlocked *${card.activeOfferLabel}* at ${venue.name}!\n'
          'Show counter code: *${card.activeRedeemCode}* (valid 3 months).';
    }
    final remaining = math.max(0, venue.stampsRequired - card.stampsCount);
    final stepWord = remaining == 1 ? 'step' : 'steps';
    return '✅ Stamped at ${venue.name}! You now have *${card.stampsCount}/${venue.stampsRequired}* stamps'
        ' ($remaining $stepWord away from ${venue.rewardTitle}).';
  }

  Future<void> deleteVenue(String venueId) async {
    final venues = await loadVenues();
    await saveVenues(venues.where((v) => v.id != venueId).toList());
  }

  /// Customer checks in via venue QR/code and earns a stamp (or unlocks reward).
  Future<({bool ok, String message, CustomerLoyaltyCard? card})> checkInByCode({
    required String venueCode,
    required String customerPhone,
    required String customerName,
    DateTime? now,
  }) async {
    final cleanCode = venueCode.trim().toUpperCase();
    final cleanPhone = customerPhone.trim();
    if (cleanCode.isEmpty || cleanPhone.isEmpty) {
      return (
        ok: false,
        message: 'Enter both a Venue Code and phone/identifier.',
        card: null,
      );
    }

    final venues = await loadVenues();
    final venue = venues.where((v) => v.code.toUpperCase() == cleanCode).firstOrNull;
    if (venue == null) {
      return (
        ok: false,
        message: 'No venue found for $cleanCode.',
        card: null,
      );
    }

    final ts = now ?? DateTime.now();
    final cards = await loadCards(now: ts);
    final idx = cards.indexWhere(
      (c) =>
          c.venueId == venue.id &&
          c.customerPhone.toLowerCase() == cleanPhone.toLowerCase(),
    );

    CustomerLoyaltyCard updated;
    if (idx == -1) {
      const stamps = 1;
      final unlocked = stamps >= venue.stampsRequired;
      updated = CustomerLoyaltyCard(
        id: 'card_${ts.microsecondsSinceEpoch}_${_randomCode('C', length: 3)}',
        venueId: venue.id,
        venueName: venue.name,
        venueCode: venue.code,
        customerPhone: cleanPhone,
        customerName: customerName.trim().isEmpty ? 'Guest' : customerName.trim(),
        stampsCount: stamps,
        totalVisits: 1,
        cycleStartedAt: ts,
        lastVisitAt: ts,
        visitHistory: [ts],
        activeRedeemCode: unlocked ? _randomCode('RWD', length: 4) : null,
        activeOfferLabel: unlocked ? venue.rewardTitle : null,
        offerExpiresAt: unlocked
            ? DateTime(ts.year, ts.month + 3, ts.day, ts.hour, ts.minute)
            : null,
        isStampReward: unlocked,
      );
      await saveCards([updated, ...cards]);
    } else {
      final existing = cards[idx];
      final expired = existing.isCycleExpired(ts);
      var nextStamps = expired ? 1 : existing.stampsCount + 1;
      if (!expired &&
          !venue.rolloverExtraStamps &&
          existing.isStampReward &&
          existing.stampsCount >= venue.stampsRequired) {
        nextStamps = venue.stampsRequired;
      }
      final nextCycleStart =
          (expired || existing.stampsCount == 0) ? ts : existing.cycleStartedAt;
      final unlocked = nextStamps >= venue.stampsRequired;
      updated = existing.copyWith(
        stampsCount: nextStamps,
        totalVisits: existing.totalVisits + 1,
        cycleStartedAt: nextCycleStart,
        lastVisitAt: ts,
        visitHistory: [...existing.visitHistory, ts],
        clearActiveOffer: expired && existing.isStampReward,
        activeRedeemCode: unlocked && (expired || !existing.hasActiveOffer)
            ? _randomCode('RWD', length: 4)
            : existing.activeRedeemCode,
        activeOfferLabel: unlocked && (expired || !existing.hasActiveOffer)
            ? venue.rewardTitle
            : existing.activeOfferLabel,
        offerExpiresAt: unlocked && (expired || !existing.hasActiveOffer)
            ? DateTime(
                nextCycleStart.year,
                nextCycleStart.month + 3,
                nextCycleStart.day,
                nextCycleStart.hour,
                nextCycleStart.minute,
              )
            : existing.offerExpiresAt,
        isStampReward: unlocked && (expired || !existing.hasActiveOffer)
            ? true
            : existing.isStampReward,
      );
      final nextCards = List<CustomerLoyaltyCard>.from(cards)..[idx] = updated;
      await saveCards(nextCards);
    }
    await _syncCardToCloud(updated);

    final stepsLeft = math.max(0, venue.stampsRequired - updated.stampsCount);
    final stepWord = stepsLeft == 1 ? 'step' : 'steps';
    final msg = updated.hasActiveOffer
        ? 'Stamped! Reward unlocked: ${updated.activeOfferLabel} (${updated.activeRedeemCode})'
        : 'Stamped at ${venue.name}! $stepsLeft $stepWord away from ${venue.rewardTitle} (${updated.stampsCount}/${venue.stampsRequired})';
    return (ok: true, message: msg, card: updated);
  }

  /// Merchant verifies & redeems a customer's 1-time code at the counter.
  Future<({bool ok, String message, CustomerLoyaltyCard? card})> redeemCode({
    required String venueId,
    required String redeemCode,
    DateTime? now,
  }) async {
    final clean = redeemCode.trim().toUpperCase();
    if (clean.isEmpty) {
      return (ok: false, message: 'Enter a customer code.', card: null);
    }

    final ref = now ?? DateTime.now();
    final cards = await loadCards(now: ref);
    final idx = cards.indexWhere(
      (c) =>
          c.venueId == venueId &&
          (c.activeRedeemCode ?? '').toUpperCase() == clean,
    );
    if (idx == -1) {
      return (
        ok: false,
        message: 'Invalid, expired, or already redeemed code "$clean".',
        card: null,
      );
    }

    final existing = cards[idx];
    if (existing.isOfferExpired(ref)) {
      final cleared = existing.copyWith(clearActiveOffer: true);
      final nextCards = List<CustomerLoyaltyCard>.from(cards)..[idx] = cleared;
      await saveCards(nextCards);
      await _syncCardToCloud(cleared);
      return (
        ok: false,
        message: 'Code "$clean" has expired.',
        card: cleared,
      );
    }
    final venues = await loadVenues();
    final venue = venues.where((v) => v.id == venueId).firstOrNull;
    final req = venue?.stampsRequired ?? 5;
    final rollover = venue?.rolloverExtraStamps ?? true;

    var nextStamps = existing.stampsCount;
    var clearOffer = true;
    String? nextCode;
    String? nextOfferLabel;
    DateTime? nextOfferExpiresAt;
    var nextIsStampReward = false;

    if (existing.isStampReward) {
      nextStamps = rollover ? math.max(0, existing.stampsCount - req) : 0;
      if (rollover && venue != null && nextStamps >= req) {
        clearOffer = false;
        nextCode = _randomCode('RWD', length: 4);
        nextOfferLabel = venue.rewardTitle;
        nextOfferExpiresAt = existing.cycleExpiresAt;
        nextIsStampReward = true;
      }
    }

    final updated = existing.copyWith(
      stampsCount: nextStamps,
      clearActiveOffer: clearOffer,
      activeRedeemCode: nextCode,
      activeOfferLabel: nextOfferLabel,
      offerExpiresAt: nextOfferExpiresAt,
      isStampReward: nextIsStampReward,
      redeemedCount: existing.redeemedCount + 1,
    );
    final nextCards = List<CustomerLoyaltyCard>.from(cards)..[idx] = updated;
    await saveCards(nextCards);
    await _syncCardToCloud(updated);

    return (
      ok: true,
      message:
          'Redeemed "${existing.activeOfferLabel ?? 'Reward'}" for ${existing.customerName}!',
      card: updated,
    );
  }

  /// Automatically issues win-back offers to customers inactive >= [venue.winBackDays].
  Future<int> runWinBackSweep({
    required BusinessVenue venue,
    DateTime? now,
  }) async {
    final ref = now ?? DateTime.now();
    final cards = await loadCards();
    var sent = 0;
    final updatedCards = <CustomerLoyaltyCard>[];

    for (final c in cards) {
      if (c.venueId != venue.id || c.hasActiveOffer) {
        updatedCards.add(c);
        continue;
      }
      final inactiveDays = ref.difference(c.lastVisitAt).inDays;
      if (inactiveDays >= venue.winBackDays) {
        sent++;
        updatedCards.add(
          c.copyWith(
            activeRedeemCode: _randomCode('WB', length: 4),
            activeOfferLabel: venue.winBackOffer,
            offerExpiresAt: ref.add(const Duration(days: 7)),
            isStampReward: false,
          ),
        );
      } else {
        updatedCards.add(c);
      }
    }

    if (sent > 0) {
      await saveCards(updatedCards);
      final campaigns = await loadCampaigns();
      await saveCampaigns([
        WinBackCampaign(
          id: 'cmp_${ref.millisecondsSinceEpoch}',
          venueId: venue.id,
          title: '${venue.winBackDays}-Day Win-Back',
          offerText: venue.winBackOffer,
          sentCount: sent,
          createdAt: ref,
        ),
        ...campaigns,
      ]);
    }
    return sent;
  }

  /// Sends a Slow-Hour Blast offer to all venue customers without an active offer.
  Future<int> sendSlowHourBlast({
    required BusinessVenue venue,
    required String offerText,
    DateTime? now,
  }) async {
    final ref = now ?? DateTime.now();
    final cleanOffer = offerText.trim().isEmpty
        ? '15% off today 3–6 PM'
        : offerText.trim();
    final cards = await loadCards();
    var sent = 0;
    final updatedCards = <CustomerLoyaltyCard>[];

    for (final c in cards) {
      if (c.venueId == venue.id && !c.hasActiveOffer) {
        sent++;
        updatedCards.add(
          c.copyWith(
            activeRedeemCode: _randomCode('SH', length: 4),
            activeOfferLabel: cleanOffer,
            offerExpiresAt: ref.add(const Duration(days: 7)),
            isStampReward: false,
          ),
        );
      } else {
        updatedCards.add(c);
      }
    }

    if (sent > 0) {
      await saveCards(updatedCards);
      final campaigns = await loadCampaigns();
      await saveCampaigns([
        WinBackCampaign(
          id: 'cmp_${ref.millisecondsSinceEpoch}',
          venueId: venue.id,
          title: 'Slow-Hour Blast',
          offerText: cleanOffer,
          sentCount: sent,
          createdAt: ref,
        ),
        ...campaigns,
      ]);
    }
    return sent;
  }

  MerchantAnalytics computeMerchantStats(
    BusinessVenue venue,
    List<CustomerLoyaltyCard> allCards, {
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final venueCards = allCards.where((c) => c.venueId == venue.id).toList();
    final totalCustomers = venueCards.length;
    final repeatCustomers =
        venueCards.where((c) => c.totalVisits >= 2).length;
    final totalVisits =
        venueCards.fold<int>(0, (acc, c) => acc + c.totalVisits);
    final totalRedemptions =
        venueCards.fold<int>(0, (acc, c) => acc + c.redeemedCount);
    final inactiveCount = venueCards
        .where((c) => ref.difference(c.lastVisitAt).inDays >= venue.winBackDays)
        .length;
    return MerchantAnalytics(
      totalCustomers: totalCustomers,
      repeatCustomers: repeatCustomers,
      totalVisits: totalVisits,
      totalRedemptions: totalRedemptions,
      estimatedRecoveredInr: totalRedemptions * venue.avgTicketInr,
      inactiveCount: inactiveCount,
      atRiskInr: inactiveCount * venue.avgTicketInr,
    );
  }

  /// Admin-only: fetches all venues & customer cards across Cloud Firestore,
  /// merged with local data.
  Future<({List<BusinessVenue> venues, List<CustomerLoyaltyCard> cards})>
      fetchAllForAdmin() async {
    final venuesMap = <String, BusinessVenue>{
      for (final v in await loadVenues()) v.id: v,
    };
    final cardsMap = <String, CustomerLoyaltyCard>{
      for (final c in await loadCards()) c.id: c,
    };
    try {
      if (await FirestoreSyncService.instance.isEnabled() &&
          await FirestoreSyncService.instance.initialize()) {
        final vSnap = await FirebaseFirestore.instance
            .collection('loyalty_venues')
            .get()
            .timeout(const Duration(seconds: 6));
        for (final vDoc in vSnap.docs) {
          final v = BusinessVenue.fromJson(vDoc.data());
          venuesMap[v.id] = v;
          final cSnap = await vDoc.reference
              .collection('cards')
              .get()
              .timeout(const Duration(seconds: 6));
          for (final cDoc in cSnap.docs) {
            final c = CustomerLoyaltyCard.fromJson(cDoc.data());
            final local = cardsMap[c.id];
            if (local == null || c.totalVisits >= local.totalVisits) {
              cardsMap[c.id] = c;
            }
          }
        }
      }
    } catch (_) {}
    return (
      venues: venuesMap.values.toList(),
      cards: cardsMap.values.toList(),
    );
  }

  Future<List<FeedbackAlert>> loadFeedbackAlerts(String venueId) async {
    try {
      if (!await FirestoreSyncService.instance.isEnabled() ||
          !FirestoreSyncService.instance.isInitialized) {
        return const [];
      }
      final snap = await FirebaseFirestore.instance
          .collection('loyalty_venues')
          .doc(venueId)
          .collection('alerts')
          .orderBy('createdAt', descending: true)
          .limit(10)
          .get()
          .timeout(const Duration(seconds: 5));
      return snap.docs
          .map((d) => FeedbackAlert.fromJson(d.data()))
          .toList();
    } catch (_) {
      return const [];
    }
  }
}
