import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../i18n.dart';
import '../models.dart';
import '../rust_bridge.dart';
import '../widgets/chat_wallpaper.dart';
import '../widgets/smooth_avatar.dart';
import 'character_form_screen.dart';
import 'group_form_screen.dart';

class ProfileScreen extends StatefulWidget {
  final String lang;
  final ConversationSummary summary;
  final List<Character> characters;

  const ProfileScreen({
    super.key,
    required this.lang,
    required this.summary,
    required this.characters,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late String _wallpaper;

  @override
  void initState() {
    super.initState();
    _wallpaper = widget.summary.conversation.wallpaper ?? '';
  }

  Future<void> _setWallpaper(String val) async {
    await RustBridge.setConversationFlags(
      id: widget.summary.conversation.id,
      wallpaper: val,
    );
    if (!mounted) return;
    setState(() => _wallpaper = val);
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.lang;
    final summary = widget.summary;
    final characters = widget.characters;
    final isDirect = summary.conversation.kind == 'direct';
    final charMap = {for (final c in characters) c.id: c};
    final members =
        summary.memberIds.map((id) => charMap[id]).whereType<Character>().toList();

    final title =
        isDirect ? (summary.character?.name ?? '?') : summary.conversation.name;
    final bio = isDirect
        ? (summary.character?.description ?? '')
        : summary.conversation.description;
    final avatarPath =
        isDirect ? summary.character?.avatarPath : summary.conversation.avatarPath;
    final colorHex =
        isDirect ? (summary.character?.bubbleColor ?? '#6366F1') : '#10B981';

    return Scaffold(
      appBar: AppBar(
        title: Text(tr(lang, isDirect ? 'profileInfo' : 'groupInfo')),
        actions: [
          IconButton(
            tooltip: tr(lang, 'edit'),
            icon: const Icon(Icons.edit_outlined),
            onPressed: () async {
              bool? deleted;
              if (isDirect && summary.character != null) {
                deleted = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CharacterFormScreen(
                      lang: lang,
                      editing: summary.character,
                    ),
                  ),
                );
              } else {
                deleted = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => GroupFormScreen(
                      lang: lang,
                      characters: characters,
                      editing: summary,
                    ),
                  ),
                );
              }
              if (!context.mounted) return;
              if (deleted == true) {
                Navigator.pop(context, 'deleted');
              } else {
                Navigator.pop(context, 'updated');
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: GestureDetector(
              onTap: () => showAvatarLightbox(
                context,
                name: title,
                avatarPath: avatarPath,
                colorHex: colorHex,
              ),
              child: SmoothAvatar(
                name: title,
                avatarPath: avatarPath,
                colorHex: colorHex,
                radius: 56,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: Text(
              title,
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          if (!isDirect)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${members.length} ${tr(lang, 'membersCount')}',
                  style: const TextStyle(color: Colors.grey),
                ),
              ),
            ),
          if (bio.trim().isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(
              tr(lang, 'bio'),
              style: Theme.of(context)
                  .textTheme
                  .labelMedium
                  ?.copyWith(color: Colors.grey),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(bio, style: const TextStyle(fontSize: 15)),
            ),
          ],
          if (!isDirect && members.isNotEmpty) ...[
            const SizedBox(height: 22),
            Text(
              tr(lang, 'members'),
              style: Theme.of(context)
                  .textTheme
                  .labelMedium
                  ?.copyWith(color: Colors.grey),
            ),
            const SizedBox(height: 8),
            ...members.map(
              (m) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: GestureDetector(
                  onTap: () => showAvatarLightbox(
                    context,
                    name: m.name,
                    avatarPath: m.avatarPath,
                    colorHex: m.bubbleColor,
                  ),
                  child: SmoothAvatar(
                    name: m.name,
                    avatarPath: m.avatarPath,
                    colorHex: m.bubbleColor,
                    radius: 18,
                  ),
                ),
                title: Text(m.name),
                subtitle: m.description.isNotEmpty
                    ? Text(
                        m.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      )
                    : null,
              ),
            ),
          ],
          const SizedBox(height: 22),
          Text(
            tr(lang, 'wallpaper'),
            style: Theme.of(context)
                .textTheme
                .labelMedium
                ?.copyWith(color: Colors.grey),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: Text(tr(lang, 'wallpaperDefault')),
                selected: _wallpaper.isEmpty,
                onSelected: (_) => _setWallpaper(''),
              ),
              for (final preset in kWallpaperPresets)
                ChoiceChip(
                  label: Text(tr(lang, wallpaperLabelKey(preset))),
                  selected: _wallpaper == preset,
                  onSelected: (_) => _setWallpaper(preset),
                ),
              ChoiceChip(
                label: Text(tr(lang, 'wallpaperCustom')),
                selected: _wallpaper.startsWith('media:'),
                onSelected: (_) async {
                  final res =
                      await FilePicker.platform.pickFiles(type: FileType.image);
                  final path = res?.files.single.path;
                  if (path == null) return;
                  final saved = await RustBridge.importMediaFile(path);
                  await _setWallpaper('media:$saved');
                },
              ),
            ],
          ),
          const SizedBox(height: 28),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.redAccent,
              side: const BorderSide(color: Colors.redAccent),
            ),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (dCtx) => AlertDialog(
                  title: Text(tr(lang, 'clearHistory')),
                  content: Text(tr(lang, 'confirmClearHistory')),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dCtx, false),
                      child: Text(tr(lang, 'cancel')),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(dCtx, true),
                      child: Text(
                        tr(lang, 'delete'),
                        style: const TextStyle(color: Colors.redAccent),
                      ),
                    ),
                  ],
                ),
              );
              if (ok == true) {
                final msgs =
                    await RustBridge.listMessages(summary.conversation.id);
                for (final m in msgs) {
                  await RustBridge.deleteMessage(m.id);
                }
                if (context.mounted) Navigator.pop(context, 'cleared');
              }
            },
            icon: const Icon(Icons.delete_sweep_outlined),
            label: Text(tr(lang, 'clearHistory')),
          ),
        ],
      ),
    );
  }
}
