enum AssistantOrbState {
  idle,
  loadingModel,
  listening,
  thinking,
  speaking,
  error,
}

enum ModelInstallStatus {
  notDownloaded,
  downloading,
  verifying,
  downloaded,
  corrupted,
  error,
}

class LocalModelSpec {
  final String id;
  final String name;
  final String provider;
  final String quantization;
  final String filename;
  final String downloadUrl;
  final String repositoryUrl;
  final int sizeBytes;
  final String sha256;
  final String license;
  final int recommendedMinRamGb;
  final int defaultContextSize;
  final bool supportsToolCalling;
  final bool disableThinkingByDefault;
  final String summary;

  const LocalModelSpec({
    required this.id,
    required this.name,
    required this.provider,
    required this.quantization,
    required this.filename,
    required this.downloadUrl,
    required this.repositoryUrl,
    required this.sizeBytes,
    required this.sha256,
    required this.license,
    required this.recommendedMinRamGb,
    required this.defaultContextSize,
    required this.supportsToolCalling,
    required this.disableThinkingByDefault,
    required this.summary,
  });

  double get sizeMb => sizeBytes / (1024 * 1024);

  String get formattedSize {
    if (sizeBytes >= 1024 * 1024 * 1024) {
      return '${(sizeBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
    return '${sizeMb.toStringAsFixed(1)} MB';
  }
}

class LocalModelCatalog {
  const LocalModelCatalog._();

  /// Verified official HuggingFace GGUF models with pinned byte sizes and
  /// SHA-256 digests retrieved from the HuggingFace LFS API.
  static const List<LocalModelSpec> models = [
    LocalModelSpec(
      id: 'qwen3-0.6b-q4_k_m',
      name: 'Qwen3 0.6B Instruct',
      provider: 'Alibaba Qwen / Unsloth',
      quantization: 'Q4_K_M',
      filename: 'Qwen3-0.6B-Q4_K_M.gguf',
      downloadUrl:
          'https://huggingface.co/unsloth/Qwen3-0.6B-GGUF/resolve/main/Qwen3-0.6B-Q4_K_M.gguf',
      repositoryUrl: 'https://huggingface.co/unsloth/Qwen3-0.6B-GGUF',
      sizeBytes: 396705472,
      sha256: 'ac2d97712095a558e31573f62f466a3f9d93990898b0ec79d7c974c1780d524a',
      license: 'Apache-2.0',
      recommendedMinRamGb: 4,
      defaultContextSize: 2048,
      supportsToolCalling: true,
      disableThinkingByDefault: true,
      summary:
          'Recommended starter model. Smallest verified download (~378 MB), '
          'fast ARM64 CPU decoding, strong instruction following & JSON tool format.',
    ),
    LocalModelSpec(
      id: 'qwen2.5-0.5b-q4_k_m',
      name: 'Qwen2.5 0.5B Instruct',
      provider: 'Alibaba Qwen (official)',
      quantization: 'Q4_K_M',
      filename: 'qwen2.5-0.5b-instruct-q4_k_m.gguf',
      downloadUrl:
          'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/qwen2.5-0.5b-instruct-q4_k_m.gguf',
      repositoryUrl: 'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF',
      sizeBytes: 491400032,
      sha256: '74a4da8c9fdbcd15bd1f6d01d621410d31c6fc00986f5eb687824e7b93d7a9db',
      license: 'Apache-2.0',
      recommendedMinRamGb: 4,
      defaultContextSize: 2048,
      supportsToolCalling: true,
      disableThinkingByDefault: false,
      summary:
          'Official Qwen quantized release (~469 MB). Very low RAM footprint, '
          'predictable direct responses, great baseline for Phase 1 benchmarks.',
    ),
    LocalModelSpec(
      id: 'qwen2.5-1.5b-q4_k_m',
      name: 'Qwen2.5 1.5B Instruct',
      provider: 'Alibaba Qwen (official)',
      quantization: 'Q4_K_M',
      filename: 'qwen2.5-1.5b-instruct-q4_k_m.gguf',
      downloadUrl:
          'https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/qwen2.5-1.5b-instruct-q4_k_m.gguf',
      repositoryUrl: 'https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF',
      sizeBytes: 1117320736,
      sha256: '6a1a2eb6d15622bf3c96857206351ba97e1af16c30d7a74ee38970e434e9407e',
      license: 'Apache-2.0',
      recommendedMinRamGb: 6,
      defaultContextSize: 4096,
      supportsToolCalling: true,
      disableThinkingByDefault: false,
      summary:
          'Balanced quality upgrade for devices with ≥6 GB RAM (e.g. POCO X7 Pro). '
          'Better reasoning and multi-step summaries at higher RAM/storage cost.',
    ),
  ];

  static LocalModelSpec byId(String id) {
    return models.firstWhere(
      (m) => m.id == id,
      orElse: () => models.first,
    );
  }
}

class ModelDownloadProgress {
  final String modelId;
  final ModelInstallStatus status;
  final int downloadedBytes;
  final int totalBytes;
  final String? errorMessage;

  const ModelDownloadProgress({
    required this.modelId,
    required this.status,
    this.downloadedBytes = 0,
    this.totalBytes = 0,
    this.errorMessage,
  });

  double get fraction {
    if (totalBytes <= 0) return 0;
    return (downloadedBytes / totalBytes).clamp(0.0, 1.0);
  }
}

class InferenceMetrics {
  final int? timeToFirstTokenMs;
  final int totalTimeMs;
  final int generatedTokens;
  final double? tokensPerSecond;

  const InferenceMetrics({
    this.timeToFirstTokenMs,
    required this.totalTimeMs,
    required this.generatedTokens,
    this.tokensPerSecond,
  });
}

class GenerationChunk {
  final String token;
  final bool done;
  final InferenceMetrics? metrics;

  const GenerationChunk({
    required this.token,
    this.done = false,
    this.metrics,
  });
}

class DeviceProfile {
  final int totalRamBytes;
  final int availableRamBytes;
  final bool lowMemory;
  final int lowMemoryThresholdBytes;
  final int freeStorageBytes;
  final int totalStorageBytes;
  final int cpuCores;
  final List<String> supportedAbis;
  final String manufacturer;
  final String brand;
  final String model;
  final String androidVersion;
  final int sdkInt;
  final bool isXiaomiOrPoco;
  final bool isOnline;

  const DeviceProfile({
    required this.totalRamBytes,
    required this.availableRamBytes,
    required this.lowMemory,
    required this.lowMemoryThresholdBytes,
    required this.freeStorageBytes,
    required this.totalStorageBytes,
    required this.cpuCores,
    required this.supportedAbis,
    required this.manufacturer,
    required this.brand,
    required this.model,
    required this.androidVersion,
    required this.sdkInt,
    required this.isXiaomiOrPoco,
    required this.isOnline,
  });

  double get totalRamGb => totalRamBytes / (1024 * 1024 * 1024);
  double get availableRamGb => availableRamBytes / (1024 * 1024 * 1024);
  double get freeStorageGb => freeStorageBytes / (1024 * 1024 * 1024);
  bool get isArm64 => supportedAbis.contains('arm64-v8a');

  /// Conservative context size recommendation based on live free RAM.
  int recommendedContextSize(LocalModelSpec model) {
    if (lowMemory || availableRamGb < 1.8) return 1024;
    if (availableRamGb < 3.5) return 2048;
    return model.defaultContextSize;
  }

  /// Conservative thread count to leave UI & system cores responsive.
  int get recommendedThreads {
    if (cpuCores <= 2) return 1;
    if (cpuCores <= 4) return 2;
    if (cpuCores <= 6) return 4;
    return (cpuCores - 2).clamp(4, 6);
  }

  String get recommendedModelId {
    if (totalRamGb >= 7.5 && freeStorageGb >= 3.0) {
      return 'qwen2.5-1.5b-q4_k_m';
    }
    return 'qwen3-0.6b-q4_k_m';
  }

  factory DeviceProfile.fromMap(Map<dynamic, dynamic> map) {
    return DeviceProfile(
      totalRamBytes: (map['totalRamBytes'] as num?)?.toInt() ?? 0,
      availableRamBytes: (map['availableRamBytes'] as num?)?.toInt() ?? 0,
      lowMemory: map['lowMemory'] as bool? ?? false,
      lowMemoryThresholdBytes:
          (map['lowMemoryThresholdBytes'] as num?)?.toInt() ?? 0,
      freeStorageBytes: (map['freeStorageBytes'] as num?)?.toInt() ?? 0,
      totalStorageBytes: (map['totalStorageBytes'] as num?)?.toInt() ?? 0,
      cpuCores: (map['cpuCores'] as num?)?.toInt() ?? 1,
      supportedAbis: (map['supportedAbis'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      manufacturer: map['manufacturer'] as String? ?? 'unknown',
      brand: map['brand'] as String? ?? 'unknown',
      model: map['model'] as String? ?? 'unknown',
      androidVersion: map['androidVersion'] as String? ?? 'unknown',
      sdkInt: (map['sdkInt'] as num?)?.toInt() ?? 0,
      isXiaomiOrPoco: map['isXiaomiOrPoco'] as bool? ?? false,
      isOnline: map['isOnline'] as bool? ?? false,
    );
  }
}
