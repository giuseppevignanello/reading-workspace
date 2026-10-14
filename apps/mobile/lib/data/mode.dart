enum WorkspaceMode { local, migrating, synced }

class CloudEntitlement {
  final bool verifiedActive;
  final DateTime? endsAt;
  const CloudEntitlement({required this.verifiedActive, required this.endsAt});
  factory CloudEntitlement.fromJson(Map<String, dynamic> json) =>
      CloudEntitlement(
        verifiedActive: json['active'] == true,
        endsAt: DateTime.tryParse(json['ends_at'] ?? ''),
      );
  bool activeAt(DateTime now) =>
      verifiedActive && endsAt != null && now.toUtc().isBefore(endsAt!.toUtc());
  bool get active => activeAt(DateTime.now());
  Map<String, dynamic> toJson() => {
    'active': verifiedActive,
    'ends_at': endsAt?.toUtc().toIso8601String(),
  };
}
