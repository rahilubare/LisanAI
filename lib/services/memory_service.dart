import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../database/local_database.dart';
import '../models/conversation_models.dart';

abstract class MemoryService {
  Future<void> saveMemory({required String key, required String value});
  Future<List<MemoryEntry>> retrieveMemory({String? query});
  Future<void> deleteMemory(String id);
  Future<void> storeConversation(Conversation conversation);

  Future<List<Conversation>> listConversations();
  Future<void> deleteConversation(String conversationId);
  Future<void> clearAllConversations();
  Future<List<ChatMessage>> loadMessages(String conversationId);
  Future<void> saveMessage(ChatMessage message);
}

class SqliteMemoryService implements MemoryService {
  SqliteMemoryService({LocalDatabase? database})
      : _database = database ?? LocalDatabase.instance;

  final LocalDatabase _database;
  final Uuid _uuid = const Uuid();

  @override
  Future<void> saveMemory({required String key, required String value}) async {
    final db = await _database.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    final trimmedKey = key.trim();
    final existing = await db.query(
      'memories',
      where: 'key = ?',
      whereArgs: [trimmedKey],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      await db.update(
        'memories',
        {'value': value.trim(), 'updated_at': now},
        where: 'key = ?',
        whereArgs: [trimmedKey],
      );
      return;
    }
    await db.insert(
      'memories',
      {
        'id': _uuid.v4(),
        'key': trimmedKey,
        'value': value.trim(),
        'created_at': now,
        'updated_at': now,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<MemoryEntry>> retrieveMemory({String? query}) async {
    final db = await _database.database;
    final q = query?.trim();
    final rows = (q == null || q.isEmpty)
        ? await db.query('memories', orderBy: 'updated_at DESC')
        : await db.query(
            'memories',
            where: 'key LIKE ? OR value LIKE ?',
            whereArgs: ['%$q%', '%$q%'],
            orderBy: 'updated_at DESC',
          );
    return rows.map(MemoryEntry.fromMap).toList();
  }

  @override
  Future<void> deleteMemory(String id) async {
    final db = await _database.database;
    await db.delete('memories', where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> storeConversation(Conversation conversation) async {
    final db = await _database.database;
    await db.insert(
      'conversations',
      conversation.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<Conversation>> listConversations() async {
    final db = await _database.database;
    final rows = await db.query(
      'conversations',
      orderBy: 'updated_at DESC',
    );
    return rows.map(Conversation.fromMap).toList();
  }

  @override
  Future<void> deleteConversation(String conversationId) async {
    final db = await _database.database;
    await db.delete(
      'conversations',
      where: 'id = ?',
      whereArgs: [conversationId],
    );
  }

  @override
  Future<void> clearAllConversations() async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.delete('messages');
      await txn.delete('conversations');
    });
  }

  @override
  Future<List<ChatMessage>> loadMessages(String conversationId) async {
    final db = await _database.database;
    final rows = await db.query(
      'messages',
      where: 'conversation_id = ?',
      whereArgs: [conversationId],
      orderBy: 'created_at ASC',
    );
    return rows.map(ChatMessage.fromMap).toList();
  }

  @override
  Future<void> saveMessage(ChatMessage message) async {
    final db = await _database.database;
    await db.insert(
      'messages',
      message.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await db.update(
      'conversations',
      {'updated_at': message.createdAt.millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [message.conversationId],
    );
  }
}
