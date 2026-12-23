/// Whether customers can book a taxi. Off = shown greyed out as "coming soon".
/// Turn on with --dart-define=TAXI_ENABLED=true, together with TAXI_ENABLED
/// on the server.
const bool taxiServiceEnabled = bool.fromEnvironment('TAXI_ENABLED');
