import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../models/player.dart';
import '../../models/saved_player_name.dart';
import '../../state/game_controller.dart';
import 'preset_chips_section.dart';

/// Modal sheet for adding new players or editing an existing player's name,
/// seating position, or removing them.
class PlayerEditorSheet extends StatefulWidget {
  const PlayerEditorSheet.add({
    super.key,
    required this.controller,
    this.onPlayerAdded,
  })  : player = null,
        playerIndex = null,
        onPlayerRemoved = null;

  const PlayerEditorSheet.edit({
    super.key,
    required this.controller,
    required Player this.player,
    required int this.playerIndex,
    this.onPlayerRemoved,
  }) : onPlayerAdded = null;

  final GameController controller;
  final Player? player;
  final int? playerIndex;
  final VoidCallback? onPlayerAdded;
  final void Function(Player player)? onPlayerRemoved;

  bool get isAddMode => player == null;

  @override
  State<PlayerEditorSheet> createState() => _PlayerEditorSheetState();
}

class _PlayerEditorSheetState extends State<PlayerEditorSheet> {
  late final TextEditingController _nameController;
  final FocusNode _focusNode = FocusNode();
  bool _didFinalize = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.player?.name ?? '');
    if (!widget.isAddMode) {
      _nameController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _nameController.text.length,
      );
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  int _currentIndex() {
    final p = widget.player;
    if (p == null) return -1;
    return widget.controller.activeGame.players
        .indexWhere((item) => item.id == p.id);
  }

  void _commitPendingName() {
    if (_didFinalize) return;
    _didFinalize = true;

    final text = _nameController.text.trim();
    if (text.isEmpty) return;

    if (widget.isAddMode) {
      widget.controller.addPlayer(text);
      widget.onPlayerAdded?.call();
    } else {
      final currentIndex = _currentIndex();
      if (currentIndex < 0) return;
      final currentPlayer = widget.controller.activeGame.players[currentIndex];
      if (text != currentPlayer.name) {
        widget.controller.renamePlayer(currentPlayer.id, text);
      }
    }
  }

  void _addAndNext() {
    widget.controller.addPlayer(_nameController.text);
    widget.onPlayerAdded?.call();
    _nameController.clear();
    setState(() {});
    _focusNode.requestFocus();
  }

  void _addFromChip(SavedPlayerName preset) {
    HapticFeedback.selectionClick();
    widget.controller.addPlayer(preset.name);
    widget.onPlayerAdded?.call();
    _nameController.clear();
    setState(() {});
    _focusNode.requestFocus();
  }

  void _renameFromChip(SavedPlayerName preset) {
    HapticFeedback.selectionClick();
    _didFinalize = true;
    final currentIndex = _currentIndex();
    if (currentIndex >= 0) {
      final currentPlayer = widget.controller.activeGame.players[currentIndex];
      widget.controller.renamePlayer(currentPlayer.id, preset.name);
    }
    Navigator.of(context).pop();
  }

  Future<void> _confirmRemoveChip(SavedPlayerName preset) async {
    HapticFeedback.mediumImpact();
    final confirmed = await showRemovePresetDialog(
      context: context,
      name: preset.name,
      message: 'Remove this name from saved player suggestions?',
    );
    if (confirmed && mounted) {
      widget.controller.removeSavedPlayerName(preset.name);
    }
  }

  void _addAndClose() {
    _commitPendingName();
    Navigator.of(context).pop();
  }

  void _saveEditAndClose() {
    _commitPendingName();
    Navigator.of(context).pop();
  }

  Future<void> _confirmAndRemove(Player player) async {
    final hasScores = widget.controller.activeGame.rounds.any(
      (r) => r.entryFor(player.id).isNotEmpty,
    );
    if (hasScores) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Remove ${player.name}?'),
          content: const Text(
            'This will remove their column and all of their scores from the current game.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: ScratchPaperColors.of(context).destructive,
              ),
              child: const Text('Remove'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    final removed = widget.controller.removePlayer(player.id);
    if (removed) {
      _didFinalize = true;
    }
    if (mounted) {
      Navigator.of(context).pop();
      if (removed) {
        widget.onPlayerRemoved?.call(player);
      }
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
          _commitPendingName();
        }
      },
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) {
              if (widget.isAddMode) {
                return _buildAddContent(context, palette);
              }
              return _buildEditContent(context, palette);
            },
          ),
        ),
      ),
    );
  }

  Widget _buildAddContent(BuildContext context, ScratchPaperColors palette) {
    final nextNumber = widget.controller.activeGame.players.length + 1;
    final canAdd = _nameController.text.trim().isNotEmpty;
    final suggestions = widget.controller.availableSavedPlayerNames();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _dragHandle(palette),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                'Add Player',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: palette.inkPrimary,
                ),
              ),
            ),
            FilledButton(
              onPressed: canAdd ? _addAndClose : null,
              child: const Text('Add'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _nameController,
          focusNode: _focusNode,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          maxLength: GameController.maxPlayerNameLength,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _addAndNext(),
          decoration: InputDecoration(
            hintText: 'Player $nextNumber',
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
          PresetChipsSection<SavedPlayerName>(
            label: 'Recent Players',
            items: suggestions,
            labelBuilder: (item) => item.name,
            onTap: _addFromChip,
            onLongPress: _confirmRemoveChip,
          ),
        ],
      ],
    );
  }

  Widget _buildEditContent(BuildContext context, ScratchPaperColors palette) {
    final player = widget.player!;
    final game = widget.controller.activeGame;
    final currentIndex = _currentIndex();
    final canMoveLeft = currentIndex > 0;
    final canMoveRight =
        currentIndex >= 0 && currentIndex < game.players.length - 1;
    final canRemove = game.players.length > 1;
    final currentName =
        currentIndex >= 0 ? game.players[currentIndex].name : player.name;
    final trimmed = _nameController.text.trim();
    final canSave = trimmed.isNotEmpty && trimmed != currentName;
    final suggestions = widget.controller.availableSavedPlayerNames();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _dragHandle(palette),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                'Edit Player',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: palette.inkPrimary,
                ),
              ),
            ),
            FilledButton(
              onPressed: canSave ? _saveEditAndClose : null,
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
          maxLength: GameController.maxPlayerNameLength,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _saveEditAndClose(),
          decoration: InputDecoration(
            labelText: 'Name',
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
          PresetChipsSection<SavedPlayerName>(
            label: 'Recent Players',
            items: suggestions,
            labelBuilder: (item) => item.name,
            onTap: _renameFromChip,
            onLongPress: _confirmRemoveChip,
          ),
          const SizedBox(height: 8),
        ] else
          const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: TextButton.icon(
                onPressed: canMoveLeft
                    ? () => widget.controller
                        .reorderPlayer(currentIndex, currentIndex - 1)
                    : null,
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: const Text('Move Left'),
              ),
            ),
            Expanded(
              child: TextButton.icon(
                onPressed: canMoveRight
                    ? () => widget.controller
                        .reorderPlayer(currentIndex, currentIndex + 1)
                    : null,
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: const Text('Move Right'),
              ),
            ),
          ],
        ),
        const Divider(height: 1),
        ListTile(
          contentPadding: EdgeInsets.zero,
          enabled: canRemove,
          leading: Icon(
            Icons.person_remove_outlined,
            color: canRemove ? palette.destructive : palette.inkSecondary,
          ),
          title: Text(
            'Remove Player',
            style: TextStyle(
              color: canRemove ? palette.destructive : palette.inkSecondary,
            ),
          ),
          subtitle: canRemove ? null : const Text('Need at least 1 player'),
          onTap: canRemove ? () => _confirmAndRemove(player) : null,
        ),
      ],
    );
  }

  Widget _dragHandle(ScratchPaperColors palette) {
    return Center(
      child: Container(
        width: 36,
        height: 4,
        decoration: BoxDecoration(
          color: palette.ruleLine,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}
