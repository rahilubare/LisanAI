enum MessageRole {
  system,
  user,
  assistant,
}

class Conversation {
  final String id;
  final String title;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? modelId;

  const Conversation({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.modelId,
  });

  Conversation copyWith({
    String? title,
    DateTime? updatedAt,
    String? modelId,
  }) {
    return Conversation(
      id: id,
      title: title ?? this.title,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      modelId: modelId ?? this.modelId,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
        'model_id': modelId,
      };

  factory Conversation.fromMap(Map<String, Object?> map) {
    return Conversation(
      id: map['id'] as String,
      title: map['title'] as String,
      createdAt:
          DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      updatedAt:
          DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int),
      modelId: map['model_id'] as String?,
    );
  }
}

class ChatMessage {
  final String id;
  final String conversationId;
  final MessageRole role;
  final String content;
  final DateTime createdAt;
  final int? tokensPerSecondX10;
  final int? ttftMs;
  final int? totalTimeMs;
  final bool isError;
  final bool isStreaming;

  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.role,
    required this.content,
    required this.createdAt,
    this.tokensPerSecondX10,
    this.ttftMs,
    this.totalTimeMs,
    this.isError = false,
    this.isStreaming = false,
  });

  double? get tokensPerSecond =>
      tokensPerSecondX10 == null ? null : tokensPerSecondX10! / 10.0;

  ChatMessage copyWith({
    String? content,
    int? tokensPerSecondX10,
    int? ttftMs,
    int? totalTimeMs,
    bool? isError,
    bool? isStreaming,
  }) {
    return ChatMessage(
      id: id,
      conversationId: conversationId,
      role: role,
      content: content ?? this.content,
      createdAt: createdAt,
      tokensPerSecondX10: tokensPerSecondX10 ?? this.tokensPerSecondX10,
      ttftMs: ttftMs ?? this.ttftMs,
      totalTimeMs: totalTimeMs ?? this.totalTimeMs,
      isError: isError ?? this.isError,
      isStreaming: isStreaming ?? this.isStreaming,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'conversation_id': conversationId,
        'role': role.name,
        'content': content,
        'created_at': createdAt.millisecondsSinceEpoch,
        'tps_x10': tokensPerSecondX10,
        'ttft_ms': ttftMs,
        'total_time_ms': totalTimeMs,
        'is_error': isError ? 1 : 0,
      };

  factory ChatMessage.fromMap(Map<String, Object?> map) {
    final roleName = map['role'] as String? ?? 'assistant';
    final role = MessageRole.values.firstWhere(
      (r) => r.name == roleName,
      orElse: () => MessageRole.assistant,
    );
    return ChatMessage(
      id: map['id'] as String,
      conversationId: map['conversation_id'] as String,
      role: role,
      content: map['content'] as String,
      createdAt:
          DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      tokensPerSecondX10: map['tps_x10'] as int?,
      ttftMs: map['ttft_ms'] as int?,
      totalTimeMs: map['total_time_ms'] as int?,
      isError: (map['is_error'] as int? ?? 0) == 1,
    );
  }
}

class MemoryEntry {
  final String id;
  final String key;
  final String value;
  final DateTime createdAt;
  final DateTime updatedAt;

  const MemoryEntry({
    required this.id,
    required this.key,
    required this.value,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'key': key,
        'value': value,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };

  factory MemoryEntry.fromMap(Map<String, Object?> map) {
    return MemoryEntry(
      id: map['id'] as String,
      key: map['key'] as String,
      value: map['value'] as String,
      createdAt:
          DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
      updatedAt:
          DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int),
    );
  }
}
