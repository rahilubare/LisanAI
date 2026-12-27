import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app/app.dart';
import 'providers/assistant_provider.dart';
import 'providers/microphone_provider.dart';
import 'services/device_info_channel.dart';
import 'services/llama_cpp_ai_service.dart';
import 'services/memory_service.dart';
import 'services/microphone_service.dart';
import 'services/settings_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  final assistantProvider = AssistantProvider(
    aiService: LlamaCppLocalAIService(),
    memoryService: SqliteMemoryService(),
    settingsService: SettingsService(),
    deviceInfoChannel: DeviceInfoChannel(),
  );

  final microphoneProvider = MicrophoneProvider(
    client: PlatformMicrophoneService(),
  );

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AssistantProvider>.value(
          value: assistantProvider,
        ),
        ChangeNotifierProvider<MicrophoneProvider>.value(
          value: microphoneProvider,
        ),
      ],
      child: const PersonalAiApp(),
    ),
  );
}
