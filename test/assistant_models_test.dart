import 'package:flutter_test/flutter_test.dart';
import 'package:personal_ai/models/assistant_models.dart';
import 'package:personal_ai/models/conversation_models.dart';

void main() {
  group('LocalModelCatalog', () {
    test('contains verified official HuggingFace GGUF models with SHA-256', () {
      expect(LocalModelCatalog.models.length, greaterThanOrEqualTo(3));
      for (final model in LocalModelCatalog.models) {
        expect(model.downloadUrl, startsWith('https://huggingface.co/'));
        expect(model.downloadUrl, endsWith('.gguf'));
        expect(model.sizeBytes, greaterThan(100 * 1024 * 1024));
        expect(model.sha256.length, equals(64));
        expect(RegExp(r'^[a-f0-9]{64}$').hasMatch(model.sha256), isTrue);
      }
    });

    test('byId falls back cleanly to first starter model', () {
      final fallback = LocalModelCatalog.byId('nonexistent-id');
      expect(fallback.id, equals(LocalModelCatalog.models.first.id));
    });
  });

  group('DeviceProfile', () {
    test('adapts context size and threads dynamically to RAM and CPU cores', () {
      final lowMem = DeviceProfile.fromMap({
        'totalRamBytes': 4 * 1024 * 1024 * 1024,
        'availableRamBytes': 1 * 1024 * 1024 * 1024,
        'lowMemory': true,
        'lowMemoryThresholdBytes': 512 * 1024 * 1024,
        'freeStorageBytes': 2 * 1024 * 1024 * 1024,
        'totalStorageBytes': 64 * 1024 * 1024 * 1024,
        'cpuCores': 4,
        'supportedAbis': ['arm64-v8a'],
        'manufacturer': 'Xiaomi',
        'brand': 'POCO',
        'model': '2412DPC0AG',
        'androidVersion': '15',
        'sdkInt': 35,
        'isXiaomiOrPoco': true,
        'isOnline': false,
      });

      final starter = LocalModelCatalog.byId('qwen3-0.6b-q4_k_m');
      expect(lowMem.recommendedContextSize(starter), equals(1024));
      expect(lowMem.recommendedThreads, equals(2));
      expect(lowMem.recommendedModelId, equals('qwen3-0.6b-q4_k_m'));
      expect(lowMem.isArm64, isTrue);

      final highMem = DeviceProfile.fromMap({
        'totalRamBytes': 12 * 1024 * 1024 * 1024,
        'availableRamBytes': 6 * 1024 * 1024 * 1024,
        'lowMemory': false,
        'lowMemoryThresholdBytes': 512 * 1024 * 1024,
        'freeStorageBytes': 100 * 1024 * 1024 * 1024,
        'totalStorageBytes': 256 * 1024 * 1024 * 1024,
        'cpuCores': 8,
        'supportedAbis': ['arm64-v8a'],
        'manufacturer': 'Xiaomi',
        'brand': 'POCO',
        'model': 'POCO X7 Pro',
        'androidVersion': '15',
        'sdkInt': 35,
        'isXiaomiOrPoco': true,
        'isOnline': true,
      });

      final balanced = LocalModelCatalog.byId('qwen2.5-1.5b-q4_k_m');
      expect(highMem.recommendedContextSize(balanced), equals(4096));
      expect(highMem.recommendedThreads, equals(6));
      expect(highMem.recommendedModelId, equals('qwen2.5-1.5b-q4_k_m'));
    });
  });

  group('SQLite model serialization', () {
    test('ChatMessage round-trips metrics and error flag cleanly', () {
      final now = DateTime.fromMillisecondsSinceEpoch(1700000000000);
      final original = ChatMessage(
        id: 'm1',
        conversationId: 'c1',
        role: MessageRole.assistant,
        content: 'Hello offline!',
        createdAt: now,
        tokensPerSecondX10: 234,
        ttftMs: 410,
        totalTimeMs: 1200,
        isError: false,
      );

      final decoded = ChatMessage.fromMap(original.toMap());
      expect(decoded.id, equals('m1'));
      expect(decoded.role, equals(MessageRole.assistant));
      expect(decoded.content, equals('Hello offline!'));
      expect(decoded.tokensPerSecond, closeTo(23.4, 0.01));
      expect(decoded.ttftMs, equals(410));
      expect(decoded.totalTimeMs, equals(1200));
      expect(decoded.isError, isFalse);
    });

    test('Conversation round-trips cleanly', () {
      final now = DateTime.fromMillisecondsSinceEpoch(1700000000000);
      final conv = Conversation(
        id: 'c1',
        title: 'Local test chat',
        createdAt: now,
        updatedAt: now,
        modelId: 'qwen3-0.6b-q4_k_m',
      );
      final decoded = Conversation.fromMap(conv.toMap());
      expect(decoded.id, equals('c1'));
      expect(decoded.title, equals('Local test chat'));
      expect(decoded.modelId, equals('qwen3-0.6b-q4_k_m'));
    });
  });
}
