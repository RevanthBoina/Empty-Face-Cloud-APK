class ProviderConfiguration {
  const ProviderConfiguration({
    required this.id,
    required this.displayName,
    required this.baseUrl,
    required this.modelId,
    required this.secretReference,
    required this.capabilityTestedAt,
  });

  final String id;
  final String displayName;
  final String baseUrl;
  final String modelId;
  final String secretReference;
  final DateTime capabilityTestedAt;

  factory ProviderConfiguration.fromRow(Map<String, Object?> row) =>
      ProviderConfiguration(
        id: row['provider_id']! as String,
        displayName: row['display_name']! as String,
        baseUrl: row['base_url']! as String,
        modelId: row['model_id']! as String,
        secretReference: row['secret_reference']! as String,
        capabilityTestedAt: DateTime.fromMillisecondsSinceEpoch(
          row['capability_tested_at']! as int,
        ),
      );
}
