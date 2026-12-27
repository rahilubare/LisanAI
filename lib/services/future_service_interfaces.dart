/// Reserved service contracts for Phases 2–4.
///
/// These interfaces define the clean boundaries specified in the architecture
/// blueprint. Implementations are intentionally deferred until Phase 1 is
/// verified on-device (no fake/placeholder behavior is wired into the UI).
library;

abstract class WakeWordService {
  Future<void> startListening();
  Future<void> stopListening();
  Future<void> configureWakeWord(String phrase);
  Stream<String> onWakeWordDetected();
}

abstract class SpeechService {
  Future<void> startRecording();
  Future<String?> stopRecording();
  Future<String> transcribe(String audioFilePath);
  Future<void> speak(String text);
  Future<void> stopSpeaking();
}

class AssistantIntent {
  final String intent;
  final Map<String, dynamic> arguments;
  final bool requiresConfirmation;

  const AssistantIntent({
    required this.intent,
    required this.arguments,
    required this.requiresConfirmation,
  });
}

abstract class AssistantOrchestrator {
  Future<String> processCommand(String input);
  Future<AssistantIntent> classifyIntent(String input);
  bool validateArguments(AssistantIntent intent);
  Future<bool> requestConfirmation(AssistantIntent intent);
  Future<String> executeTool(AssistantIntent intent);
  Future<String> generateResponse(String context);
}

abstract class AndroidAutomationService {
  Future<bool> openApplication(String appNameOrPackage);
  Future<List<Map<String, String>>> findContact(String nameQuery);
  Future<bool> initiateCall(String phoneNumber);
  Future<bool> createReminder({
    required String title,
    required DateTime triggerAt,
  });
  Future<List<Map<String, String>>> readNotifications();
  Future<bool> prepareWhatsAppMessage({
    required String phoneNumber,
    required String message,
  });
  Future<bool> openWhatsAppConversation(String phoneNumber);
}

abstract class EmailService {
  Future<bool> authenticateGmail();
  Future<List<Map<String, String>>> listUnreadEmails({int maxResults = 20});
  Future<List<Map<String, String>>> searchEmails(String query);
  Future<String> summarizeEmails(List<Map<String, String>> emails);
}
