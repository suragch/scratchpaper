import 'package:material_ui/material_ui.dart';

import '../state/game_controller.dart';
import '../ui/scorepad/scorepad_screen.dart';
import 'theme.dart';

class ScratchPaperApp extends StatefulWidget {
  const ScratchPaperApp({
    super.key,
    required this.controller,
  });

  final GameController controller;

  @override
  State<ScratchPaperApp> createState() => _ScratchPaperAppState();
}

class _ScratchPaperAppState extends State<ScratchPaperApp> {
  late final AppLifecycleListener _lifecycleListener;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        widget.controller.reassertWakelock();
      },
    );
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ScratchPaper',
      debugShowCheckedModeBanner: false,
      theme: buildScratchPaperTheme(brightness: Brightness.light),
      darkTheme: buildScratchPaperTheme(brightness: Brightness.dark),
      themeMode: ThemeMode.system,
      home: ScorepadScreen(controller: widget.controller),
    );
  }
}
