/// The kinds of notifications the customer turns on and off.
enum NotificationSetting {
  trips('notif_trip', usually: true),
  promotions('notif_promo', usually: true);

  const NotificationSetting(this.key, {required this.usually});

  /// The name on the device and on the server.
  final String key;

  /// What holds until the customer chooses.
  final bool usually;
}
