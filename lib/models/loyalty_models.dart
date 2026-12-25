class BusinessVenue {
  final String id;
  final String name;
  final String category;
  final String code; // e.g. VEN-CAFE01
  final int stampsRequired;
  final String rewardTitle;
  final int avgTicketInr;
  final int winBackDays;
  final String winBackOffer;
  final String merchantWhatsApp;
  final String googleReviewUrl;
  final bool rolloverExtraStamps;
  final DateTime createdAt;

  const BusinessVenue({
    required this.id,
    required this.name,
    required this.category,
    required this.code,
    this.stampsRequired = 5,
    required this.rewardTitle,
    this.avgTicketInr = 250,
    this.winBackDays = 14,
    this.winBackOffer = '20% off your next visit',
    this.merchantWhatsApp = '',
    this.googleReviewUrl = '',
    this.rolloverExtraStamps = true,
    required this.createdAt,
  });

  BusinessVenue copyWith({
    String? name,
    String? category,
    int? stampsRequired,
    String? rewardTitle,
    int? avgTicketInr,
    int? winBackDays,
    String? winBackOffer,
    String? merchantWhatsApp,
    String? googleReviewUrl,
    bool? rolloverExtraStamps,
  }) {
    return BusinessVenue(
      id: id,
      name: name ?? this.name,
      category: category ?? this.category,
      code: code,
      stampsRequired: stampsRequired ?? this.stampsRequired,
      rewardTitle: rewardTitle ?? this.rewardTitle,
      avgTicketInr: avgTicketInr ?? this.avgTicketInr,
      winBackDays: winBackDays ?? this.winBackDays,
      winBackOffer: winBackOffer ?? this.winBackOffer,
      merchantWhatsApp: merchantWhatsApp ?? this.merchantWhatsApp,
      googleReviewUrl: googleReviewUrl ?? this.googleReviewUrl,
      rolloverExtraStamps: rolloverExtraStamps ?? this.rolloverExtraStamps,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category,
        'code': code,
        'stampsRequired': stampsRequired,
        'rewardTitle': rewardTitle,
        'avgTicketInr': avgTicketInr,
        'winBackDays': winBackDays,
        'winBackOffer': winBackOffer,
        if (merchantWhatsApp.isNotEmpty) 'merchantWhatsApp': merchantWhatsApp,
        if (googleReviewUrl.isNotEmpty) 'googleReviewUrl': googleReviewUrl,
        'rolloverExtraStamps': rolloverExtraStamps,
        'createdAt': createdAt.toIso8601String(),
      };

  factory BusinessVenue.fromJson(Map<String, dynamic> json) => BusinessVenue(
        id: (json['id'] as String?) ?? '',
        name: (json['name'] as String?) ?? 'Local Venue',
        category: (json['category'] as String?) ?? 'Café',
        code: (json['code'] as String?) ?? '',
        stampsRequired: (json['stampsRequired'] as num?)?.toInt() ?? 5,
        rewardTitle: (json['rewardTitle'] as String?) ?? 'Free Coffee',
        avgTicketInr: (json['avgTicketInr'] as num?)?.toInt() ?? 250,
        winBackDays: (json['winBackDays'] as num?)?.toInt() ?? 14,
        winBackOffer:
            (json['winBackOffer'] as String?) ?? '20% off your next visit',
        merchantWhatsApp: (json['merchantWhatsApp'] as String?) ?? '',
        googleReviewUrl: (json['googleReviewUrl'] as String?) ?? '',
        rolloverExtraStamps: json['rolloverExtraStamps'] as bool? ?? true,
        createdAt:
            DateTime.tryParse((json['createdAt'] as String?) ?? '') ??
                DateTime.now(),
      );
}

class CustomerLoyaltyCard {
  final String id;
  final String venueId;
  final String venueName;
  final String venueCode;
  final String customerPhone;
  final String customerName;
  final int stampsCount;
  final int totalVisits;
  final DateTime cycleStartedAt;
  final DateTime lastVisitAt;
  final List<DateTime> visitHistory;
  final String? activeRedeemCode;
  final String? activeOfferLabel;
  final DateTime? offerExpiresAt;
  final bool isStampReward;
  final int redeemedCount;

  CustomerLoyaltyCard({
    required this.id,
    required this.venueId,
    required this.venueName,
    required this.venueCode,
    required this.customerPhone,
    required this.customerName,
    this.stampsCount = 0,
    this.totalVisits = 0,
    DateTime? cycleStartedAt,
    required this.lastVisitAt,
    List<DateTime>? visitHistory,
    this.activeRedeemCode,
    this.activeOfferLabel,
    this.offerExpiresAt,
    this.isStampReward = false,
    this.redeemedCount = 0,
  })  : cycleStartedAt = cycleStartedAt ?? lastVisitAt,
        visitHistory = visitHistory ?? [lastVisitAt];

  DateTime get cycleExpiresAt => DateTime(
        cycleStartedAt.year,
        cycleStartedAt.month + 3,
        cycleStartedAt.day,
        cycleStartedAt.hour,
        cycleStartedAt.minute,
      );

  bool isCycleExpired([DateTime? now]) =>
      !(now ?? DateTime.now()).isBefore(cycleExpiresAt);

  bool isOfferExpired([DateTime? now]) =>
      offerExpiresAt != null && !(now ?? DateTime.now()).isBefore(offerExpiresAt!);

  bool get hasActiveOffer =>
      activeRedeemCode != null &&
      activeRedeemCode!.trim().isNotEmpty &&
      !isOfferExpired();

  CustomerLoyaltyCard copyWith({
    int? stampsCount,
    int? totalVisits,
    DateTime? cycleStartedAt,
    DateTime? lastVisitAt,
    List<DateTime>? visitHistory,
    String? activeRedeemCode,
    String? activeOfferLabel,
    DateTime? offerExpiresAt,
    bool clearActiveOffer = false,
    bool? isStampReward,
    int? redeemedCount,
  }) {
    return CustomerLoyaltyCard(
      id: id,
      venueId: venueId,
      venueName: venueName,
      venueCode: venueCode,
      customerPhone: customerPhone,
      customerName: customerName,
      stampsCount: stampsCount ?? this.stampsCount,
      totalVisits: totalVisits ?? this.totalVisits,
      cycleStartedAt: cycleStartedAt ?? this.cycleStartedAt,
      lastVisitAt: lastVisitAt ?? this.lastVisitAt,
      visitHistory: visitHistory ?? this.visitHistory,
      activeRedeemCode:
          clearActiveOffer ? null : (activeRedeemCode ?? this.activeRedeemCode),
      activeOfferLabel:
          clearActiveOffer ? null : (activeOfferLabel ?? this.activeOfferLabel),
      offerExpiresAt:
          clearActiveOffer ? null : (offerExpiresAt ?? this.offerExpiresAt),
      isStampReward:
          clearActiveOffer ? false : (isStampReward ?? this.isStampReward),
      redeemedCount: redeemedCount ?? this.redeemedCount,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'venueId': venueId,
        'venueName': venueName,
        'venueCode': venueCode,
        'customerPhone': customerPhone,
        'customerName': customerName,
        'stampsCount': stampsCount,
        'totalVisits': totalVisits,
        'cycleStartedAt': cycleStartedAt.toIso8601String(),
        'lastVisitAt': lastVisitAt.toIso8601String(),
        'visitHistory': visitHistory.map((d) => d.toIso8601String()).toList(),
        if (activeRedeemCode != null) 'activeRedeemCode': activeRedeemCode,
        if (activeOfferLabel != null) 'activeOfferLabel': activeOfferLabel,
        if (offerExpiresAt != null)
          'offerExpiresAt': offerExpiresAt!.toIso8601String(),
        'isStampReward': isStampReward,
        'redeemedCount': redeemedCount,
      };

  factory CustomerLoyaltyCard.fromJson(Map<String, dynamic> json) {
    final lastVisit =
        DateTime.tryParse((json['lastVisitAt'] as String?) ?? '') ??
            DateTime.now();
    final rawHistory = json['visitHistory'] as List<dynamic>?;
    final parsedHistory = rawHistory
            ?.map((e) => DateTime.tryParse(e.toString()))
            .whereType<DateTime>()
            .toList() ??
        [lastVisit];
    return CustomerLoyaltyCard(
      id: (json['id'] as String?) ?? '',
      venueId: (json['venueId'] as String?) ?? '',
      venueName: (json['venueName'] as String?) ?? 'Local Venue',
      venueCode: (json['venueCode'] as String?) ?? '',
      customerPhone: (json['customerPhone'] as String?) ?? '',
      customerName: (json['customerName'] as String?) ?? 'Guest',
      stampsCount: (json['stampsCount'] as num?)?.toInt() ?? 0,
      totalVisits: (json['totalVisits'] as num?)?.toInt() ?? 0,
      cycleStartedAt:
          DateTime.tryParse((json['cycleStartedAt'] as String?) ?? '') ??
              lastVisit,
      lastVisitAt: lastVisit,
      visitHistory: parsedHistory.isEmpty ? [lastVisit] : parsedHistory,
      activeRedeemCode: json['activeRedeemCode'] as String?,
      activeOfferLabel: json['activeOfferLabel'] as String?,
      offerExpiresAt: DateTime.tryParse(
        (json['offerExpiresAt'] as String?) ?? '',
      ),
      isStampReward: json['isStampReward'] as bool? ?? false,
      redeemedCount: (json['redeemedCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class WinBackCampaign {
  final String id;
  final String venueId;
  final String title;
  final String offerText;
  final int sentCount;
  final DateTime createdAt;

  const WinBackCampaign({
    required this.id,
    required this.venueId,
    required this.title,
    required this.offerText,
    required this.sentCount,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'venueId': venueId,
        'title': title,
        'offerText': offerText,
        'sentCount': sentCount,
        'createdAt': createdAt.toIso8601String(),
      };

  factory WinBackCampaign.fromJson(Map<String, dynamic> json) =>
      WinBackCampaign(
        id: (json['id'] as String?) ?? '',
        venueId: (json['venueId'] as String?) ?? '',
        title: (json['title'] as String?) ?? 'Win-Back',
        offerText: (json['offerText'] as String?) ?? '',
        sentCount: (json['sentCount'] as num?)?.toInt() ?? 0,
        createdAt:
            DateTime.tryParse((json['createdAt'] as String?) ?? '') ??
                DateTime.now(),
      );
}

class MerchantAnalytics {
  final int totalCustomers;
  final int repeatCustomers;
  final int totalVisits;
  final int totalRedemptions;
  final int estimatedRecoveredInr;
  final int inactiveCount;
  final int atRiskInr;

  const MerchantAnalytics({
    required this.totalCustomers,
    required this.repeatCustomers,
    required this.totalVisits,
    required this.totalRedemptions,
    required this.estimatedRecoveredInr,
    this.inactiveCount = 0,
    this.atRiskInr = 0,
  });

  int get repeatRatePercent => totalCustomers == 0
      ? 0
      : ((repeatCustomers / totalCustomers) * 100).round();
}

class FeedbackAlert {
  final String id;
  final String venueId;
  final String customerPhone;
  final String customerName;
  final int rating;
  final String? comment;
  final DateTime createdAt;

  const FeedbackAlert({
    required this.id,
    required this.venueId,
    required this.customerPhone,
    required this.customerName,
    required this.rating,
    this.comment,
    required this.createdAt,
  });

  factory FeedbackAlert.fromJson(Map<String, dynamic> json) => FeedbackAlert(
        id: (json['id'] as String?) ?? '',
        venueId: (json['venueId'] as String?) ?? '',
        customerPhone: (json['customerPhone'] as String?) ?? '',
        customerName: (json['customerName'] as String?) ?? 'Guest',
        rating: (json['rating'] as num?)?.toInt() ?? 3,
        comment: json['comment'] as String?,
        createdAt:
            DateTime.tryParse((json['createdAt'] as String?) ?? '') ??
                DateTime.now(),
      );
}

class BusinessTemplate {
  final String category;
  final String emoji;
  final int stampsRequired;
  final String rewardTitle;
  final int avgTicketInr;
  final int winBackDays;
  final String winBackOffer;
  final List<String> slowHourPresets;

  const BusinessTemplate({
    required this.category,
    required this.emoji,
    required this.stampsRequired,
    required this.rewardTitle,
    required this.avgTicketInr,
    required this.winBackDays,
    required this.winBackOffer,
    required this.slowHourPresets,
  });

  static const List<BusinessTemplate> presets = [
    BusinessTemplate(
      category: 'Café / Tea',
      emoji: '☕',
      stampsRequired: 5,
      rewardTitle: 'Free Coffee / Chai',
      avgTicketInr: 200,
      winBackDays: 14,
      winBackOffer: '20% off your next cup',
      slowHourPresets: [
        '20% off 3–6 PM today',
        'Free cookie with any coffee',
        'Bring a friend: 20% off',
      ],
    ),
    BusinessTemplate(
      category: 'Salon / Parlour',
      emoji: '✂️',
      stampsRequired: 4,
      rewardTitle: 'Free Hair Wash / Trim',
      avgTicketInr: 500,
      winBackDays: 21,
      winBackOffer: '₹100 off your next haircut',
      slowHourPresets: [
        '₹100 off today before 5 PM',
        'Free head massage with haircut',
        '20% off weekday grooming',
      ],
    ),
    BusinessTemplate(
      category: 'Restaurant / Bakery',
      emoji: '🍽️',
      stampsRequired: 5,
      rewardTitle: 'Free Dessert / Starter',
      avgTicketInr: 450,
      winBackDays: 14,
      winBackOffer: '15% off your next meal',
      slowHourPresets: [
        '15% off lunch 12–3 PM',
        'Free dessert on orders ₹400+',
        'Combo deal: ₹50 off today',
      ],
    ),
    BusinessTemplate(
      category: 'Gym / Fitness',
      emoji: '🏋️',
      stampsRequired: 7,
      rewardTitle: '1 Free PT / Guest Pass',
      avgTicketInr: 800,
      winBackDays: 10,
      winBackOffer: 'Free protein shake on comeback',
      slowHourPresets: [
        'Bring a friend free today',
        'Free body-checkup this week',
        '20% off monthly renewal',
      ],
    ),
    BusinessTemplate(
      category: 'Kirana / Retail',
      emoji: '🛒',
      stampsRequired: 5,
      rewardTitle: '₹100 Off Next Bill',
      avgTicketInr: 350,
      winBackDays: 14,
      winBackOffer: '5% extra off today',
      slowHourPresets: [
        '5% off orders above ₹500',
        'Free home delivery today',
        'Weekend special: ₹50 off',
      ],
    ),
  ];

  static const List<String> seasonalPresets = [
    '🏏 Match Night: 20% off during live overs',
    '🎉 Weekend Special: Buy 2 Get 1 Free',
    '🌧️ Monsoon Treat: Free hot chai / coffee',
    '🪔 Festive Offer: ₹100 off bills ₹499+',
  ];

  static BusinessTemplate forCategory(String category) {
    final lower = category.toLowerCase();
    return presets.firstWhere(
      (t) =>
          t.category.toLowerCase() == lower ||
          t.category.toLowerCase().contains(lower) ||
          lower.contains(t.category.split(' ').first.toLowerCase()),
      orElse: () => presets.first,
    );
  }
}
