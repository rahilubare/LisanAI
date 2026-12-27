import '../models/assistant_models.dart';
import '../models/conversation_models.dart';

class LocalAIException implements Exception {
  final String message;
  final String? code;
  final Object? cause;

  const LocalAIException(this.message, {this.code, this.cause});

  @override
  String toString() =>
      code == null ? message : 'LocalAIException($code): $message';
}

/// Core local inference contract.
///
/// Implementations MUST operate 100% offline after a model is downloaded,
/// MUST never silently fall back to a cloud LLM, and MUST verify file
/// integrity before initializing model weights.
abstract class LocalAIService {
  String get engineName;
  String get engineVersionNote;
  String? get loadedModelId;

  /// Returns true only if a verified model is currently initialized in RAM.
  bool isModelReady();

  /// Returns the installation status of a catalog model on disk.
  Future<ModelInstallStatus> getModelStatus(String modelId);

  /// Streams download + SHA-256 verification progress for [modelId].
  Stream<ModelDownloadProgress> downloadModel(
    String modelId, {
    int? freeStorageBytes,
  });

  /// Cancels an active download if one is running.
  void cancelDownload();

  /// Verifies an already-downloaded model's exact byte size and SHA-256 hash.
  Future<bool> verifyModelIntegrity(String modelId);

  /// Loads a verified local model into memory for offline inference.
  Future<void> initialize({
    required String modelId,
    int? contextSize,
    int? threads,
  });

  /// Generates a single complete response locally (non-streaming helper).
  Future<String> generateResponse({
    required List<ChatMessage> messages,
    required String systemPrompt,
    int maxTokens = 384,
    double temperature = 0.6,
  });

  /// Streams tokens locally as they are decoded on-device.
  Stream<GenerationChunk> generateResponseStream({
    required List<ChatMessage> messages,
    required String systemPrompt,
    int maxTokens = 384,
    double temperature = 0.6,
  });

  /// Cancels the active token generation stream if one is running.
  void cancelGeneration();

  /// Unloads model weights from memory and frees native buffers.
  Future<void> unloadModel();

  /// Deletes a downloaded model file (and partial download) from local storage.
  Future<void> deleteModel(String modelId);

  /// Returns absolute path to the private on-device models directory.
  Future<String> getModelsDirectoryPath();
}
