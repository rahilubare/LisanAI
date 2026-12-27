import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/assistant_provider.dart';
import '../providers/microphone_provider.dart';
import '../screens/home_screen.dart';
import '../theme/app_theme.dart';

class PersonalAiApp extends StatefulWidget {
  const PersonalAiApp({super.key});

  @override
  State<PersonalAiApp> createState() => _PersonalAiAppState();
}

class _PersonalAiAppState extends State<PersonalAiApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AssistantProvider>().bootstrap();
      context.read<MicrophoneProvider>().bootstrap();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<MicrophoneProvider>().syncStatus();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      context.read<AssistantProvider>().onAppLifecyclePaused();
    }
  }

  @override
  void didHaveMemoryPressure() {
    final provider = context.read<AssistantProvider>();
    if (provider.isModelReady && !provider.isGenerating) {
      provider.unloadModel(
        reason: 'Flutter low-memory signal received. Model unloaded safely.',
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final displayName =
        context.select<AssistantProvider, String>((p) => p.settings.displayName);

    return MaterialApp(
      title: displayName,
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: AppTheme.dark(),
      home: const HomeScreen(),
    );
  }
}
