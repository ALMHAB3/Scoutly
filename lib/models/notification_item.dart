enum NotifKind { booking, cancel, chat, promo, reminder }

/// The page a notification is about.
enum NotificationPage { trips, tripRequests, passport, visa, offer }

class NotificationItem {
  final String id;
  final NotifKind kind;
  final String title;
  final String subtitle;
  final String? titleAr;
  final String? subtitleAr;
  final DateTime createdAt;
  final bool isRead;
  final int? serverId;
  final String? targetType;
  final int? targetId;
  final String? offerId;
  final String? bookingRef;

  const NotificationItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.createdAt,
    this.isRead = false,
    this.titleAr,
    this.subtitleAr,
    this.serverId,
    this.targetType,
    this.targetId,
    this.offerId,
    this.bookingRef,
  });

  /// Null when it only tells something.
  NotificationPage? get page => switch (targetType) {
        'trip' || 'booking' => NotificationPage.trips,
        'trip_request' => NotificationPage.tripRequests,
        'passport' => NotificationPage.passport,
        'visa' => NotificationPage.visa,
        'offer' => NotificationPage.offer,
        _ => null,
      };

  String localizedTitle(String languageCode) =>
      languageCode == 'ar' ? titleAr ?? title : title;

  String localizedSubtitle(String languageCode) =>
      languageCode == 'ar' ? subtitleAr ?? subtitle : subtitle;

  NotificationItem copyWith({bool? isRead}) => NotificationItem(
        id: id,
        kind: kind,
        title: title,
        subtitle: subtitle,
        titleAr: titleAr,
        subtitleAr: subtitleAr,
        createdAt: createdAt,
        isRead: isRead ?? this.isRead,
        serverId: serverId,
        targetType: targetType,
        targetId: targetId,
        offerId: offerId,
        bookingRef: bookingRef,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'title': title,
        'subtitle': subtitle,
        'created_at': createdAt.toIso8601String(),
        'is_read': isRead,
        if (bookingRef != null) 'booking_ref': bookingRef,
      };

  factory NotificationItem.fromJson(Map<String, dynamic> j) {
    final id = j['id']?.toString() ?? '';
    final kindName = j['kind']?.toString();
    return NotificationItem(
      id: id,
      kind: NotifKind.values.firstWhere(
        (kind) => kind.name == kindName,
        orElse: () => NotifKind.booking,
      ),
      title: j['title']?.toString() ?? '',
      subtitle: j['subtitle']?.toString() ?? '',
      createdAt: DateTime.tryParse(j['created_at']?.toString() ?? '') ??
          DateTime.now(),
      isRead: j['is_read'] == true,
      bookingRef: j['booking_ref']?.toString(),
    );
  }

  factory NotificationItem.fromServerJson(Map<String, dynamic> json) {
    final id = _notificationInteger(json['id']);
    final kindName = json['kind']?.toString();
    return NotificationItem(
      id: 'server-$id',
      serverId: id,
      kind: NotifKind.values.firstWhere(
        (kind) => kind.name == kindName,
        orElse: () => NotifKind.booking,
      ),
      title: json['title_en']?.toString() ?? '',
      titleAr: json['title_ar']?.toString(),
      subtitle: json['body_en']?.toString() ?? '',
      subtitleAr: json['body_ar']?.toString(),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
      isRead: json['is_read'] == true,
      targetType: json['target_type']?.toString(),
      targetId: _notificationInteger(json['target_id']),
      offerId: json['offer_id']?.toString(),
      bookingRef: json['booking_ref']?.toString(),
    );
  }

  static int? _notificationInteger(Object? value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '');
  }
}
