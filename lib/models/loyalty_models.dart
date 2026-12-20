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
  final DateTime lastVisitAt;
  final String? activeRedeemCode;
  final String? activeOfferLabel;
  final bool isStampReward;
  final int redeemedCount;

  const CustomerLoyaltyCard({
    required this.id,
    required this.venueId,
    required this.venueName,
    required this.venueCode,
    required this.customerPhone,
    required this.customerName,
    this.stampsCount = 0,
    this.totalVisits = 0,
    required this.lastVisitAt,
    this.activeRedeemCode,
    this.activeOfferLabel,
    this.isStampReward = false,
    this.redeemedCount = 0,
  });

  bool get hasActiveOffer =>
      activeRedeemCode != null && activeRedeemCode!.trim().isNotEmpty;

  CustomerLoyaltyCard copyWith({
    int? stampsCount,
    int? totalVisits,
    DateTime? lastVisitAt,
    String? activeRedeemCode,
    String? activeOfferLabel,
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
      lastVisitAt: lastVisitAt ?? this.lastVisitAt,
      activeRedeemCode:
          clearActiveOffer ? null : (activeRedeemCode ?? this.activeRedeemCode),
      activeOfferLabel:
          clearActiveOffer ? null : (activeOfferLabel ?? this.activeOfferLabel),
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
        'lastVisitAt': lastVisitAt.toIso8601String(),
        if (activeRedeemCode != null) 'activeRedeemCode': activeRedeemCode,
        if (activeOfferLabel != null) 'activeOfferLabel': activeOfferLabel,
        'isStampReward': isStampReward,
        'redeemedCount': redeemedCount,
      };

  factory CustomerLoyaltyCard.fromJson(Map<String, dynamic> json) =>
      CustomerLoyaltyCard(
        id: (json['id'] as String?) ?? '',
        venueId: (json['venueId'] as String?) ?? '',
        venueName: (json['venueName'] as String?) ?? 'Local Venue',
        venueCode: (json['venueCode'] as String?) ?? '',
        customerPhone: (json['customerPhone'] as String?) ?? '',
        customerName: (json['customerName'] as String?) ?? 'Guest',
        stampsCount: (json['stampsCount'] as num?)?.toInt() ?? 0,
        totalVisits: (json['totalVisits'] as num?)?.toInt() ?? 0,
        lastVisitAt:
            DateTime.tryParse((json['lastVisitAt'] as String?) ?? '') ??
                DateTime.now(),
        activeRedeemCode: json['activeRedeemCode'] as String?,
        activeOfferLabel: json['activeOfferLabel'] as String?,
        isStampReward: json['isStampReward'] as bool? ?? false,
        redeemedCount: (json['redeemedCount'] as num?)?.toInt() ?? 0,
      );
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
