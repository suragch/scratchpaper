import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../models/saved_game_preset.dart';
import '../../state/game_controller.dart';
import 'preset_chips_section.dart';

/// Modal bottom sheet for naming the active game or selecting a previously
/// played game (automatically applying its remembered win condition).
class GameNameSheet extends StatefulWidget {
  const GameNameSheet({
    super.key,
    required this.controller,
  });

  final GameController controller;

  @override
  State<GameNameSheet> createState() => _GameNameSheetState();
}

class _GameNameSheetState extends State<GameNameSheet> {
  late final TextEditingController _nameController;
  late final String _initialTitle;
  bool _didFinalize = false;
  bool _hasEditedText = false;

  @override
  void initState() {
    super.initState();
    _initialTitle = (widget.controller.activeGame.title ?? '').trim();
    _nameController = TextEditingController(text: _initialTitle);
    if (_initialTitle.isNotEmpty) {
      _nameController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _nameController.text.length,
      );
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _commitPendingTitle() {
    if (_didFinalize) return;
    _didFinalize = true;

    if (!_hasEditedText) return;
    final trimmed = _nameController.text.trim();
    if (trimmed == _initialTitle) return;
    widget.controller.setGameTitle(trimmed);
  }

  void _saveAndClose() {
    _commitPendingTitle();
    Navigator.of(context).pop();
  }

  void _selectFromChip(SavedGamePreset preset) {
    HapticFeedback.selectionClick();
    _didFinalize = true;
    widget.controller.setGameTitle(preset.name);
    Navigator.of(context).pop();
  }

  Future<void> _confirmRemoveChip(SavedGamePreset preset) async {
    HapticFeedback.mediumImpact();
    final confirmed = await showRemovePresetDialog(
      context: context,
      name: preset.name,
      message: 'Remove this game and its saved win mode from suggestions?',
    );
    if (confirmed && mounted) {
      widget.controller.removeSavedGamePreset(preset.name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ScratchPaperColors.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _commitPendingTitle();
        }
      },
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              final canSave = _nameController.text.trim() != _initialTitle;
              final suggestions = widget.controller.matchingSavedGamePresets(
                query: _hasEditedText ? _nameController.text : '',
              );

              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: palette.ruleLine,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Game Name',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: palette.inkPrimary,
                          ),
                        ),
                      ),
                      FilledButton(
                        onPressed: canSave ? _saveAndClose : null,
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _nameController,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    maxLength: GameController.maxGameTitleLength,
                    onChanged: (_) => setState(() => _hasEditedText = true),
                    onSubmitted: (_) => _saveAndClose(),
                    decoration: InputDecoration(
                      hintText: 'e.g., Book & Run',
                      filled: true,
                      fillColor: palette.headerSurface,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: palette.ruleLine),
                      ),
                    ),
                  ),
                  if (suggestions.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    PresetChipsSection<SavedGamePreset>(
                      label: 'Recent Games',
                      items: suggestions,
                      labelBuilder: (item) => item.name,
                      onTap: _selectFromChip,
                      onLongPress: _confirmRemoveChip,
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
