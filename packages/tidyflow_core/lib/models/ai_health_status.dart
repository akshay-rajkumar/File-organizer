enum AiConnectionState {
  connected,
  missingKey,
  invalidKey,
  rateLimited,
  offline,
}

class AiHealthStatus {
  const AiHealthStatus({
    required this.state,
    required this.message,
    this.latencyMs,
    this.statusCode,
  });

  final AiConnectionState state;
  final String message;
  final int? latencyMs;
  final int? statusCode;

  bool get isConnected => state == AiConnectionState.connected;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiHealthStatus &&
          other.state == state &&
          other.message == message &&
          other.latencyMs == latencyMs &&
          other.statusCode == statusCode);

  @override
  int get hashCode => Object.hash(state, message, latencyMs, statusCode);
}
