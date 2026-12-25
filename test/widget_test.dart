import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_roi/main.dart';
import 'package:life_roi/models/loyalty_models.dart';
import 'package:life_roi/providers/loyalty_provider.dart';
import 'package:life_roi/screens/admin_console_screen.dart';
import 'package:life_roi/services/loyalty_engine_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('LoyaltyEngineService handles stamp check-ins, redemption, and win-back',
      () async {
    final venue = await LoyaltyEngineService.instance.createVenue(
      name: 'Third Wave',
      category: 'Café',
      stampsRequired: 2,
      rewardTitle: 'Free Filter Coffee',
      avgTicketInr: 300,
      winBackDays: 14,
      winBackOffer: '20% off comeback',
    );

    final visit1 = await LoyaltyEngineService.instance.checkInByCode(
      venueCode: venue.code,
      customerPhone: '9876543210',
      customerName: 'Riya',
      now: DateTime(2026, 12, 1, 10, 0),
    );
    expect(visit1.ok, isTrue);
    expect(visit1.card!.stampsCount, 1);
    expect(visit1.card!.hasActiveOffer, isFalse);

    final visit2 = await LoyaltyEngineService.instance.checkInByCode(
      venueCode: venue.code,
      customerPhone: '9876543210',
      customerName: 'Riya',
      now: DateTime(2026, 12, 3, 10, 0),
    );
    expect(visit2.ok, isTrue);
    expect(visit2.card!.hasActiveOffer, isTrue);
    final redeemCode = visit2.card!.activeRedeemCode!;

    final redeemed = await LoyaltyEngineService.instance.redeemCode(
      venueId: venue.id,
      redeemCode: redeemCode,
    );
    expect(redeemed.ok, isTrue);
    expect(redeemed.card!.redeemedCount, 1);
    expect(redeemed.card!.stampsCount, 0);

    final winBackSent = await LoyaltyEngineService.instance.runWinBackSweep(
      venue: venue,
      now: DateTime(2026, 12, 18, 10, 0),
    );
    expect(winBackSent, 1);

    final cards = await LoyaltyEngineService.instance.loadCards();
    final stats = LoyaltyEngineService.instance.computeMerchantStats(
      venue,
      cards,
      now: DateTime(2026, 12, 18, 10, 0),
    );
    expect(stats.totalCustomers, 1);
    expect(stats.repeatRatePercent, 100);
    expect(stats.estimatedRecoveredInr, 300);
    expect(stats.inactiveCount, 1);
    expect(stats.atRiskInr, 300);
  });

  test('LoyaltyEngineService sends Slow-Hour Blast to eligible guests',
      () async {
    final venue = await LoyaltyEngineService.instance.createVenue(
      name: 'Roast House',
      category: 'Café',
      stampsRequired: 5,
      rewardTitle: 'Free Pastry',
    );
    await LoyaltyEngineService.instance.checkInByCode(
      venueCode: venue.code,
      customerPhone: '9000000001',
      customerName: 'Kabir',
    );

    final sent = await LoyaltyEngineService.instance.sendSlowHourBlast(
      venue: venue,
      offerText: '15% off today 3-6 PM',
    );
    expect(sent, 1);

    final cards = await LoyaltyEngineService.instance.loadCards();
    expect(cards.first.activeRedeemCode, startsWith('SH-'));
    expect(cards.first.activeOfferLabel, '15% off today 3-6 PM');
  });

  testWidgets('time app opens directly to Business Overview and loads demo café on 320px',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const LoopPerksApp());
    await tester.pumpAndSettle();

    expect(find.text('TimeLine · Counter'), findsOneWidget);
    await tester.tap(find.text('Load Demo Café'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Third Wave Coffee'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('LoyaltyEngineService builds rotating WhatsApp QR URI', () async {
    final venue = await LoyaltyEngineService.instance.createVenue(
      name: 'Blue Tokai',
      category: 'Café',
      rewardTitle: 'Free Cortado',
      merchantWhatsApp: '9876543210',
    );
    expect(venue.merchantWhatsApp, '919876543210');

    final t1 = DateTime(2026, 12, 21, 10, 0, 15);
    final t2 = DateTime(2026, 12, 21, 10, 1, 15);
    final tok1 =
        LoyaltyEngineService.instance.generateRotatingToken(venue.code, now: t1);
    final tok2 =
        LoyaltyEngineService.instance.generateRotatingToken(venue.code, now: t2);
    expect(tok1.length, 6);
    expect(tok1, isNot(tok2));

    final uri = LoyaltyEngineService.instance.buildWhatsAppCheckInUri(
      venue,
      dynamicToken: true,
      now: t1,
    );
    expect(uri.host, 'wa.me');
    expect(uri.path, '/919876543210');
    expect(uri.queryParameters['text'], contains(tok1));
  });

  test('LoyaltyProvider supports Owner PIN lock/unlock and seasonal presets',
      () async {
    expect(BusinessTemplate.seasonalPresets.length, 4);
    final provider = LoyaltyProvider();
    await provider.setOwnerPin('1234');
    expect(provider.hasOwnerPin, isTrue);
    provider.lockCashierMode();
    expect(provider.isCashierLocked, isTrue);
    expect(provider.unlockWithPin('0000'), isFalse);
    expect(provider.unlockWithPin('1234'), isTrue);
    expect(provider.isCashierLocked, isFalse);
  });

  test('LoyaltyEngineService resets stamps after 3 months from 1st scan',
      () async {
    final venue = await LoyaltyEngineService.instance.createVenue(
      name: 'Cycle Cafe',
      category: 'Café',
      stampsRequired: 5,
      rewardTitle: 'Free Coffee',
    );
    final scan1 = DateTime(2026, 1, 10, 10, 0);
    await LoyaltyEngineService.instance.checkInByCode(
      venueCode: venue.code,
      customerPhone: '9888888888',
      customerName: 'Neha',
      now: scan1,
    );
    await LoyaltyEngineService.instance.checkInByCode(
      venueCode: venue.code,
      customerPhone: '9888888888',
      customerName: 'Neha',
      now: DateTime(2026, 2, 15, 10, 0),
    );

    // 3 months later (Apr 10), stamps reset to 1 on new scan while totalVisits increments.
    final after3Months = await LoyaltyEngineService.instance.checkInByCode(
      venueCode: venue.code,
      customerPhone: '9888888888',
      customerName: 'Neha',
      now: DateTime(2026, 4, 10, 10, 0),
    );
    expect(after3Months.card!.stampsCount, 1);
    expect(after3Months.card!.totalVisits, 3);
    expect(after3Months.card!.cycleStartedAt, DateTime(2026, 4, 10, 10, 0));
  });

  test('LoyaltyEngineService supports both rollover and cap extra-stamp modes',
      () async {
    final rolloverVenue = await LoyaltyEngineService.instance.createVenue(
      name: 'Rollover Cafe',
      category: 'Café',
      stampsRequired: 2,
      rewardTitle: 'Free Coffee',
      rolloverExtraStamps: true,
    );
    for (var i = 0; i < 3; i++) {
      await LoyaltyEngineService.instance.checkInByCode(
        venueCode: rolloverVenue.code,
        customerPhone: '9111111111',
        customerName: 'Sam',
      );
    }
    var cards = await LoyaltyEngineService.instance.loadCards();
    final rollCard = cards.firstWhere((c) => c.venueId == rolloverVenue.id);
    expect(rollCard.stampsCount, 3);
    final resRoll = await LoyaltyEngineService.instance.redeemCode(
      venueId: rolloverVenue.id,
      redeemCode: rollCard.activeRedeemCode!,
    );
    expect(resRoll.card!.stampsCount, 1);

    final capVenue = await LoyaltyEngineService.instance.createVenue(
      name: 'Cap Cafe',
      category: 'Café',
      stampsRequired: 2,
      rewardTitle: 'Free Tea',
      rolloverExtraStamps: false,
    );
    for (var i = 0; i < 3; i++) {
      await LoyaltyEngineService.instance.checkInByCode(
        venueCode: capVenue.code,
        customerPhone: '9222222222',
        customerName: 'Tara',
      );
    }
    cards = await LoyaltyEngineService.instance.loadCards();
    final capCard = cards.firstWhere((c) => c.venueId == capVenue.id);
    expect(capCard.stampsCount, 2);
    final resCap = await LoyaltyEngineService.instance.redeemCode(
      venueId: capVenue.id,
      redeemCode: capCard.activeRedeemCode!,
    );
    expect(resCap.card!.stampsCount, 0);
  });

  test('visitHistory tracks exact timestamps and fetchAllForAdmin aggregates venues & cards', () async {
    SharedPreferences.setMockInitialValues({});
    final v1 = await LoyaltyEngineService.instance.createVenue(
      name: 'Roast House',
      category: 'Café',
      stampsRequired: 5,
      rewardTitle: 'Free Cold Brew',
    );
    final v2 = await LoyaltyEngineService.instance.createVenue(
      name: 'Slice Lab',
      category: 'Bakery',
      stampsRequired: 4,
      rewardTitle: 'Free Croissant',
    );

    final t1 = DateTime(2026, 12, 10, 10, 30);
    final t2 = DateTime(2026, 12, 15, 18, 15);
    final t3 = DateTime(2026, 12, 20, 9, 0);

    await LoyaltyEngineService.instance.checkInByCode(
      venueCode: v1.code,
      customerPhone: '9888877777',
      customerName: 'Aarav',
      now: t1,
    );
    await LoyaltyEngineService.instance.checkInByCode(
      venueCode: v1.code,
      customerPhone: '9888877777',
      customerName: 'Aarav',
      now: t2,
    );
    await LoyaltyEngineService.instance.checkInByCode(
      venueCode: v2.code,
      customerPhone: '9888877777',
      customerName: 'Aarav',
      now: t3,
    );

    final adminData = await LoyaltyEngineService.instance.fetchAllForAdmin();
    expect(adminData.venues.length, 2);
    expect(adminData.cards.length, 2);

    final v1Card = adminData.cards.firstWhere((c) => c.venueId == v1.id);
    expect(v1Card.visitHistory.length, 2);
    expect(v1Card.visitHistory.first, t1);
    expect(v1Card.visitHistory.last, t2);

    final v2Card = adminData.cards.firstWhere((c) => c.venueId == v2.id);
    expect(v2Card.visitHistory, [t3]);
  });

  testWidgets('AdminConsoleScreen restricts access to allowed admin email only', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      MaterialApp(
        home: AdminConsoleScreen(
          onAuthenticate: (email, password) async =>
              email == 'ashokkumar1599@gmail.com' && password == 'MySecret99',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Platform Admin Only'), findsOneWidget);
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));

    await tester.enterText(fields.at(0), 'merchant@cafe.com');
    await tester.enterText(fields.at(1), 'MySecret99');
    await tester.tap(find.text('Sign In as Admin'));
    await tester.pumpAndSettle();
    expect(find.text('Access restricted to Platform Admin only.'), findsOneWidget);

    await tester.enterText(fields.at(0), 'ashokkumar1599@gmail.com');
    await tester.enterText(fields.at(1), 'MySecret99');
    await tester.tap(find.text('Sign In as Admin'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('TimeLine · Platform Admin'), findsOneWidget);

    await tester.tap(find.byTooltip('Sign Out & Lock'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Platform Admin Only'), findsOneWidget);
  });

  test('Win-back and blast codes expire after 7 days and cannot be redeemed', () async {
    SharedPreferences.setMockInitialValues({});
    final venue = await LoyaltyEngineService.instance.createVenue(
      name: 'Expiry Brew',
      category: 'Café',
      stampsRequired: 5,
      rewardTitle: 'Free Latte',
      winBackDays: 10,
    );

    final visitTime = DateTime(2026, 12, 1, 10, 0);
    await LoyaltyEngineService.instance.checkInByCode(
      venueCode: venue.code,
      customerPhone: '9555544444',
      customerName: 'Neha',
      now: visitTime,
    );

    final sweepTime = visitTime.add(const Duration(days: 12));
    final sent = await LoyaltyEngineService.instance.runWinBackSweep(
      venue: venue,
      now: sweepTime,
    );
    expect(sent, 1);

    final cards = await LoyaltyEngineService.instance.loadCards(now: sweepTime);
    final code = cards.first.activeRedeemCode!;
    expect(code.startsWith('WB-'), isTrue);

    final afterExpiry = sweepTime.add(const Duration(days: 8));
    final res = await LoyaltyEngineService.instance.redeemCode(
      venueId: venue.id,
      redeemCode: code,
      now: afterExpiry,
    );
    expect(res.ok, isFalse);
  });

  test('buildStampConfirmationMessage formats stamp progress and reward unlock', () {
    final venue = BusinessVenue(
      id: 'v_msg',
      name: 'Filter Spot',
      category: 'Café',
      code: 'VEN-111222',
      stampsRequired: 5,
      rewardTitle: 'Free Filter Coffee',
      createdAt: DateTime(2026, 12, 1),
    );
    final inProgress = CustomerLoyaltyCard(
      id: 'c1',
      venueId: venue.id,
      venueName: venue.name,
      venueCode: venue.code,
      customerPhone: '9876543210',
      customerName: 'Riya',
      stampsCount: 3,
      totalVisits: 3,
      lastVisitAt: DateTime(2026, 12, 10),
    );
    final msg1 = LoyaltyEngineService.buildStampConfirmationMessage(venue, inProgress);
    expect(msg1, contains('3/5'));
    expect(msg1, contains('2 steps away from Free Filter Coffee'));

    final unlocked = inProgress.copyWith(
      stampsCount: 5,
      activeRedeemCode: 'RWD-9988',
      activeOfferLabel: 'Free Filter Coffee',
      isStampReward: true,
    );
    final msg2 = LoyaltyEngineService.buildStampConfirmationMessage(venue, unlocked);
    expect(msg2, contains('RWD-9988'));
    expect(msg2, contains('Free Filter Coffee'));
  });
}
