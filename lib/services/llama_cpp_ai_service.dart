import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:llamadart/llamadart.dart' as llama;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../database/local_database.dart';
import '../models/assistant_models.dart';
import '../models/conversation_models.dart';
import 'local_ai_service.dart';

/// Production Phase 1 local inference service powered by `llamadart` (llama.cpp).
///
/// Guarantees:
/// - Zero API keys, zero telemetry, zero cloud LLM fallback.
/// - Resumable HTTPS downloads from pinned official HuggingFace model URLs.
/// - Streaming SHA-256 and exact byte-size validation before registration.
/// - CPU-first ARM64 execution (`ComputeDevice.cpu`) with mmap for low RAM overhead.
/// - Full offline operation once weights are downloaded and verified.
class LlamaCppLocalAIService implements LocalAIService {
  LlamaCppLocalAIService({LocalDatabase? database})
      : _database = database ?? LocalDatabase.instance;

  final LocalDatabase _database;

  llama.LlamaEngine? _engine;
  String? _loadedModelId;
  http.Client? _downloadClient;
  bool _downloadCancelled = false;
  bool _generationCancelled = false;

  @override
  String get engineName => 'llama.cpp (llamadart 0.37.0)';

  @override
  String get engineVersionNote =>
      'Active replacement for archived cactus-flutter / cactus-kotlin '
      '(see Settings → Engine & Privacy Audit for details).';

  @override
  String? get loadedModelId => _loadedModelId;

  @override
  bool isModelReady() => _engine != null && _loadedModelId != null;

  @override
  Future<String> getModelsDirectoryPath() async {
    final appDir = await getApplicationSupportDirectory();
    final modelsDir = Directory(p.join(appDir.path, 'models'));
    if (!await modelsDir.exists()) {
      await modelsDir.create(recursive: true);
    }
    return modelsDir.path;
  }

  Future<File> _modelFile(LocalModelSpec spec) async {
    final dir = await getModelsDirectoryPath();
    return File(p.join(dir, spec.filename));
  }

  Future<File> _partFile(LocalModelSpec spec) async {
    final dir = await getModelsDirectoryPath();
    return File(p.join(dir, '${spec.filename}.part'));
  }

  @override
  Future<ModelInstallStatus> getModelStatus(String modelId) async {
    final spec = LocalModelCatalog.byId(modelId);
    final file = await _modelFile(spec);
    if (!await file.exists()) {
      return ModelInstallStatus.notDownloaded;
    }
    final length = await file.length();
    if (length != spec.sizeBytes) {
      return ModelInstallStatus.corrupted;
    }
    final db = await _database.database;
    final rows = await db.query(
      'model_registry',
      where: 'model_id = ?',
      whereArgs: [spec.id],
      limit: 1,
    );
    if (rows.isEmpty) {
      return ModelInstallStatus.downloaded;
    }
    final recordedHash = rows.first['sha256'] as String?;
    final recordedSize = rows.first['size_bytes'] as int?;
    if (recordedHash == spec.sha256 && recordedSize == spec.sizeBytes) {
      return ModelInstallStatus.downloaded;
    }
    return ModelInstallStatus.corrupted;
  }

  @override
  Stream<ModelDownloadProgress> downloadModel(
    String modelId, {
    int? freeStorageBytes,
  }) async* {
    final spec = LocalModelCatalog.byId(modelId);
    _downloadCancelled = false;

    if (freeStorageBytes != null) {
      // Require model size + 250 MB safety headroom.
      const headroom = 250 * 1024 * 1024;
      if (freeStorageBytes < spec.sizeBytes + headroom) {
        yield ModelDownloadProgress(
          modelId: spec.id,
          status: ModelInstallStatus.error,
          totalBytes: spec.sizeBytes,
          errorMessage:
              'Not enough free storage. Need at least '
              '${((spec.sizeBytes + headroom) / (1024 * 1024)).toStringAsFixed(0)} MB free.',
        );
        return;
      }
    }

    final finalFile = await _modelFile(spec);
    final partFile = await _partFile(spec);

    // If a complete file already exists, verify integrity instead of re-downloading.
    if (await finalFile.exists() && await finalFile.length() == spec.sizeBytes) {
      yield ModelDownloadProgress(
        modelId: spec.id,
        status: ModelInstallStatus.verifying,
        downloadedBytes: spec.sizeBytes,
        totalBytes: spec.sizeBytes,
      );
      final valid = await verifyModelIntegrity(spec.id);
      if (valid) {
        yield ModelDownloadProgress(
          modelId: spec.id,
          status: ModelInstallStatus.downloaded,
          downloadedBytes: spec.sizeBytes,
          totalBytes: spec.sizeBytes,
        );
        return;
      }
      await finalFile.delete();
    }

    int existingBytes = 0;
    if (await partFile.exists()) {
      existingBytes = await partFile.length();
      if (existingBytes > spec.sizeBytes) {
        await partFile.delete();
        existingBytes = 0;
      }
    }

    final client = http.Client();
    _downloadClient = client;
    IOSink? sink;

    try {
      final request = http.Request('GET', Uri.parse(spec.downloadUrl));
      request.headers['User-Agent'] = 'PersonalAI-Android/1.0';
      if (existingBytes > 0) {
        request.headers['Range'] = 'bytes=$existingBytes-';
      }

      yield ModelDownloadProgress(
        modelId: spec.id,
        status: ModelInstallStatus.downloading,
        downloadedBytes: existingBytes,
        totalBytes: spec.sizeBytes,
      );

      final response = await client.send(request);
      if (response.statusCode != 200 && response.statusCode != 206) {
        yield ModelDownloadProgress(
          modelId: spec.id,
          status: ModelInstallStatus.error,
          downloadedBytes: existingBytes,
          totalBytes: spec.sizeBytes,
          errorMessage:
              'Download failed with HTTP ${response.statusCode}. '
              'Check your internet connection and retry.',
        );
        return;
      }

      // If server ignored Range header and sent 200, restart cleanly.
      final appendMode = response.statusCode == 206 && existingBytes > 0;
      if (!appendMode && existingBytes > 0) {
        existingBytes = 0;
        if (await partFile.exists()) {
          await partFile.delete();
        }
      }

      final fileSink = partFile.openWrite(
        mode: appendMode ? FileMode.append : FileMode.write,
      );
      sink = fileSink;

      int downloaded = existingBytes;
      int lastEmitBytes = downloaded;
      DateTime lastEmitTime = DateTime.now();

      await for (final chunk in response.stream) {
        if (_downloadCancelled) {
          await fileSink.flush();
          await fileSink.close();
          sink = null;
          yield ModelDownloadProgress(
            modelId: spec.id,
            status: ModelInstallStatus.notDownloaded,
            downloadedBytes: downloaded,
            totalBytes: spec.sizeBytes,
            errorMessage: 'Download paused. Resume anytime.',
          );
          return;
        }
        fileSink.add(chunk);
        downloaded += chunk.length;

        final now = DateTime.now();
        if (downloaded - lastEmitBytes >= 512 * 1024 ||
            now.difference(lastEmitTime).inMilliseconds >= 200 ||
            downloaded >= spec.sizeBytes) {
          lastEmitBytes = downloaded;
          lastEmitTime = now;
          yield ModelDownloadProgress(
            modelId: spec.id,
            status: ModelInstallStatus.downloading,
            downloadedBytes: downloaded,
            totalBytes: spec.sizeBytes,
          );
        }
      }

      await fileSink.flush();
      await fileSink.close();
      sink = null;

      final actualSize = await partFile.length();
      if (actualSize != spec.sizeBytes) {
        yield ModelDownloadProgress(
          modelId: spec.id,
          status: ModelInstallStatus.corrupted,
          downloadedBytes: actualSize,
          totalBytes: spec.sizeBytes,
          errorMessage:
              'Size mismatch: expected ${spec.sizeBytes} bytes, got $actualSize bytes.',
        );
        return;
      }

      yield ModelDownloadProgress(
        modelId: spec.id,
        status: ModelInstallStatus.verifying,
        downloadedBytes: actualSize,
        totalBytes: spec.sizeBytes,
      );

      final actualHash = await _computeFileSha256(partFile);
      if (actualHash != spec.sha256) {
        await partFile.delete();
        yield ModelDownloadProgress(
          modelId: spec.id,
          status: ModelInstallStatus.corrupted,
          downloadedBytes: 0,
          totalBytes: spec.sizeBytes,
          errorMessage:
              'SHA-256 checksum mismatch! Partial file deleted for safety. '
              'Please retry download.',
        );
        return;
      }

      if (await finalFile.exists()) {
        await finalFile.delete();
      }
      await partFile.rename(finalFile.path);
      await _recordVerifiedModel(spec, finalFile.path);

      yield ModelDownloadProgress(
        modelId: spec.id,
        status: ModelInstallStatus.downloaded,
        downloadedBytes: spec.sizeBytes,
        totalBytes: spec.sizeBytes,
      );
    } on SocketException catch (e) {
      yield ModelDownloadProgress(
        modelId: spec.id,
        status: ModelInstallStatus.error,
        downloadedBytes: await partFile.exists() ? await partFile.length() : 0,
        totalBytes: spec.sizeBytes,
        errorMessage:
            'Internet connection required to download models (${e.message}).',
      );
    } catch (e) {
      if (_downloadCancelled) {
        yield ModelDownloadProgress(
          modelId: spec.id,
          status: ModelInstallStatus.notDownloaded,
          downloadedBytes:
              await partFile.exists() ? await partFile.length() : 0,
          totalBytes: spec.sizeBytes,
          errorMessage: 'Download cancelled.',
        );
      } else {
        yield ModelDownloadProgress(
          modelId: spec.id,
          status: ModelInstallStatus.error,
          downloadedBytes:
              await partFile.exists() ? await partFile.length() : 0,
          totalBytes: spec.sizeBytes,
          errorMessage: 'Download error: $e',
        );
      }
    } finally {
      await sink?.flush();
      await sink?.close();
      client.close();
      if (identical(_downloadClient, client)) {
        _downloadClient = null;
      }
    }
  }

  @override
  void cancelDownload() {
    _downloadCancelled = true;
    _downloadClient?.close();
  }

  @override
  Future<bool> verifyModelIntegrity(String modelId) async {
    final spec = LocalModelCatalog.byId(modelId);
    final file = await _modelFile(spec);
    if (!await file.exists()) return false;
    final size = await file.length();
    if (size != spec.sizeBytes) return false;
    final digest = await _computeFileSha256(file);
    if (digest != spec.sha256) return false;
    await _recordVerifiedModel(spec, file.path);
    return true;
  }

  Future<String> _computeFileSha256(File file) async {
    final output = _DigestSink();
    final input = sha256.startChunkedConversion(output);
    await for (final chunk in file.openRead()) {
      input.add(chunk);
    }
    input.close();
    return output.value.toString();
  }

  Future<void> _recordVerifiedModel(LocalModelSpec spec, String path) async {
    final db = await _database.database;
    await db.insert(
      'model_registry',
      {
        'model_id': spec.id,
        'file_path': path,
        'sha256': spec.sha256,
        'size_bytes': spec.sizeBytes,
        'verified_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> initialize({
    required String modelId,
    int? contextSize,
    int? threads,
  }) async {
    final spec = LocalModelCatalog.byId(modelId);
    if (_loadedModelId == spec.id && _engine != null) {
      return;
    }

    await unloadModel();

    final file = await _modelFile(spec);
    if (!await file.exists()) {
      throw LocalAIException(
        'Model "${spec.name}" is not downloaded yet. '
        'Download it over Wi-Fi/internet to enable offline inference.',
        code: 'MODEL_NOT_DOWNLOADED',
      );
    }

    final size = await file.length();
    if (size != spec.sizeBytes) {
      throw LocalAIException(
        'Model "${spec.name}" failed size verification ($size != ${spec.sizeBytes}). '
        'Please re-download it.',
        code: 'MODEL_CORRUPTED',
      );
    }

    try {
      final ctx = (contextSize ?? spec.defaultContextSize).clamp(1024, 4096);
      final nThreads = (threads ?? 4).clamp(1, 8);
      final engine = await llama.LlamaEngine.load(
        llama.LlamaModel(llama.ModelSource.path(file.path)),
        params: llama.ModelParams(
          contextSize: ctx,
          device: llama.ComputeDevice.cpu,
          gpuLayers: 0,
          numberOfThreads: nThreads,
          numberOfThreadsBatch: nThreads,
          useMmap: true,
          useMlock: false,
        ),
      );
      _engine = engine;
      _loadedModelId = spec.id;
    } catch (e) {
      _engine = null;
      _loadedModelId = null;
      throw LocalAIException(
        'Failed to initialize "${spec.name}" on device: $e',
        code: 'INIT_FAILED',
        cause: e,
      );
    }
  }

  @override
  Future<String> generateResponse({
    required List<ChatMessage> messages,
    required String systemPrompt,
    int maxTokens = 384,
    double temperature = 0.6,
  }) async {
    final buffer = StringBuffer();
    await for (final chunk in generateResponseStream(
      messages: messages,
      systemPrompt: systemPrompt,
      maxTokens: maxTokens,
      temperature: temperature,
    )) {
      buffer.write(chunk.token);
    }
    return buffer.toString().trim();
  }

  @override
  Stream<GenerationChunk> generateResponseStream({
    required List<ChatMessage> messages,
    required String systemPrompt,
    int maxTokens = 384,
    double temperature = 0.6,
  }) async* {
    final engine = _engine;
    final modelId = _loadedModelId;
    if (engine == null || modelId == null) {
      throw const LocalAIException(
        'No local model is loaded. Download and initialize a model first.',
        code: 'MODEL_NOT_READY',
      );
    }

    final spec = LocalModelCatalog.byId(modelId);
    _generationCancelled = false;

    final llamaMessages = <llama.LlamaChatMessage>[
      if (systemPrompt.trim().isNotEmpty)
        llama.LlamaChatMessage.fromText(
          role: llama.LlamaChatRole.system,
          text: systemPrompt.trim(),
        ),
      ...messages
          .where((m) => !m.isError && m.content.trim().isNotEmpty)
          .map(
            (m) => llama.LlamaChatMessage.fromText(
              role: switch (m.role) {
                MessageRole.system => llama.LlamaChatRole.system,
                MessageRole.user => llama.LlamaChatRole.user,
                MessageRole.assistant => llama.LlamaChatRole.assistant,
              },
              text: m.content,
            ),
          ),
    ];

    final stopwatch = Stopwatch()..start();
    int? ttftMs;
    int tokenChunks = 0;

    try {
      final stream = engine.create(
        llamaMessages,
        params: llama.GenerationParams(
          maxTokens: maxTokens,
          temp: temperature,
          topP: 0.9,
          topK: 40,
        ),
        enableThinking: !spec.disableThinkingByDefault,
      );

      await for (final chunk in stream) {
        if (_generationCancelled) {
          break;
        }
        final text = chunk.text;
        if (text.isNotEmpty) {
          ttftMs ??= stopwatch.elapsedMilliseconds;
          tokenChunks += 1;
          yield GenerationChunk(token: text);
        }
      }

      stopwatch.stop();
      final totalMs = stopwatch.elapsedMilliseconds.clamp(1, 3600000);
      final decodeMs = (totalMs - (ttftMs ?? 0)).clamp(1, totalMs);
      final tps = tokenChunks > 0 ? (tokenChunks / (decodeMs / 1000.0)) : null;

      yield GenerationChunk(
        token: '',
        done: true,
        metrics: InferenceMetrics(
          timeToFirstTokenMs: ttftMs,
          totalTimeMs: totalMs,
          generatedTokens: tokenChunks,
          tokensPerSecond: tps,
        ),
      );
    } catch (e) {
      throw LocalAIException(
        'On-device inference error: $e',
        code: 'INFERENCE_FAILED',
        cause: e,
      );
    }
  }

  @override
  void cancelGeneration() {
    _generationCancelled = true;
  }

  @override
  Future<void> unloadModel() async {
    cancelGeneration();
    final engine = _engine;
    _engine = null;
    _loadedModelId = null;
    if (engine != null) {
      try {
        await engine.dispose();
      } catch (_) {
        // Best-effort cleanup during low-memory teardown.
      }
    }
  }

  @override
  Future<void> deleteModel(String modelId) async {
    if (_loadedModelId == modelId) {
      await unloadModel();
    }
    final spec = LocalModelCatalog.byId(modelId);
    final file = await _modelFile(spec);
    final part = await _partFile(spec);
    if (await file.exists()) {
      await file.delete();
    }
    if (await part.exists()) {
      await part.delete();
    }
    final db = await _database.database;
    await db.delete(
      'model_registry',
      where: 'model_id = ?',
      whereArgs: [spec.id],
    );
  }
}

class _DigestSink implements Sink<Digest> {
  Digest? _value;

  Digest get value {
    final result = _value;
    if (result == null) {
      throw StateError('SHA-256 digest was not finalized.');
    }
    return result;
  }

  @override
  void add(Digest data) {
    _value = data;
  }

  @override
  void close() {}
}
