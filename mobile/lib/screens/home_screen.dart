import 'dart:async';
import 'package:flutter/material.dart';
import 'package:ota_update/ota_update.dart';
import '../draft_store.dart';
import '../i18n.dart';
import '../models.dart';
import '../rust_bridge.dart';
import '../updater.dart';
import '../widgets/smooth_avatar.dart';
import 'character_form_screen.dart';
import 'chat_screen.dart';
import 'group_form_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  final AppSettings settings;
  final ValueChanged<AppSettings> onSettingsChanged;

  const HomeScreen({
    super.key,
    required this.settings,
    required this.onSettingsChanged,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Character> _characters = [];
  List<ConversationSummary> _conversations = [];
  List<SearchMessageHit> _messageHits = [];
  int _searchSeq = 0;
  String _search = '';
  String _filter = 'all';
  Timer? _syncTimer;

  @override
  void initState() {
    super.initState();
    _refresh();
    _syncTimer = Timer.periodic(const Duration(seconds: 12), (_) => _autoSync());
    if (!RustBridge.useSyncInTests) {
      _checkUpdate();
    }
  }

  Future<void> _checkUpdate() async {
    try {
      final update = await AppUpdate.check();
      if (update == null || !mounted) return;
      final lang = widget.settings.language;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => _UpdateDialog(lang: lang, update: update),
      );
    } catch (_) {
      // Ignore network errors on offline startup
    }
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    super.dispose();
  }

  Future<void> _onSearchChanged(String v) async {
    setState(() => _search = v);
    final trimmed = v.trim();
    final seq = ++_searchSeq;
    if (trimmed.isEmpty) {
      setState(() => _messageHits = []);
      return;
    }
    try {
      final hits = await RustBridge.searchMessages(trimmed);
      if (mounted && seq == _searchSeq) {
        setState(() => _messageHits = hits);
      }
    } catch (_) {
      if (mounted && seq == _searchSeq) {
        setState(() => _messageHits = []);
      }
    }
  }

  Future<void> _refresh() async {
    final chars = await RustBridge.listCharacters();
    final convs = await RustBridge.listConversations();
    if (!mounted) return;
    setState(() {
      _characters = chars;
      _conversations = convs;
    });
  }

  Future<void> _autoSync() async {
    try {
      final paired = await RustBridge.listPairedDevices();
      if (paired.isEmpty) return;
      final peers = await RustBridge.discoverLanPeers();
      bool changed = false;
      for (final p in peers.where((e) => e.isPaired)) {
        final report = await RustBridge.syncWithPeer(p.host, p.port, p.deviceId);
        if (report.charactersMerged > 0 ||
            report.conversationsMerged > 0 ||
            report.messagesMerged > 0 ||
            report.membersMerged > 0) {
          changed = true;
        }
      }
      if (changed) await _refresh();
    } catch (_) {
      // Ignore background LAN sync errors silently
    }
  }

  String _formatSmartListDate(int? ms, String lang) {
    if (ms == null) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    final now = DateTime.now();
    final startOfToday = DateTime(now.year, now.month, now.day);
    final startOfYesterday = startOfToday.subtract(const Duration(days: 1));
    final startOfMsg = DateTime(dt.year, dt.month, dt.day);

    if (startOfMsg == startOfToday) {
      final h = dt.hour.toString().padLeft(2, '0');
      final m = dt.minute.toString().padLeft(2, '0');
      return '$h:$m';
    }
    if (startOfMsg == startOfYesterday) {
      return tr(lang, 'yesterday');
    }
    final d = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    if (dt.year == now.year) {
      return lang == 'pt' ? '$d/$mo' : '$mo/$d';
    }
    final yy = (dt.year % 100).toString().padLeft(2, '0');
    return lang == 'pt' ? '$d/$mo/$yy' : '$mo/$d/$yy';
  }

  void _showCreateMenu() {
    final lang = widget.settings.language;
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.person_add_outlined),
              title: Text(tr(lang, 'newCharacter')),
              onTap: () async {
                Navigator.pop(ctx);
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CharacterFormScreen(lang: lang),
                  ),
                );
                await _refresh();
              },
            ),
            ListTile(
              leading: const Icon(Icons.group_add_outlined),
              title: Text(tr(lang, 'newGroup')),
              onTap: () async {
                Navigator.pop(ctx);
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => GroupFormScreen(
                      lang: lang,
                      characters: _characters,
                    ),
                  ),
                );
                await _refresh();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showConversationMenu(ConversationSummary item) {
    final lang = widget.settings.language;
    final isPinned = item.conversation.pinnedAt != null;
    final isArchived = item.conversation.archivedAt != null;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(
                  isPinned ? Icons.push_pin_outlined : Icons.push_pin),
              title: Text(tr(lang, isPinned ? 'unpin' : 'pin')),
              onTap: () async {
                Navigator.pop(ctx);
                await RustBridge.setConversationFlags(
                  id: item.conversation.id,
                  pinned: !isPinned,
                );
                await _refresh();
              },
            ),
            ListTile(
              leading: Icon(isArchived
                  ? Icons.unarchive_outlined
                  : Icons.archive_outlined),
              title: Text(tr(lang, isArchived ? 'unarchive' : 'archive')),
              onTap: () async {
                Navigator.pop(ctx);
                await RustBridge.setConversationFlags(
                  id: item.conversation.id,
                  archived: !isArchived,
                );
                await _refresh();
              },
            ),
          ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.settings.language;
    final archivedCount =
        _conversations.where((c) => c.conversation.archivedAt != null).length;
    final filtered = _conversations.where((c) {
      final isArchived = c.conversation.archivedAt != null;
      if (_filter == 'archived') {
        if (!isArchived) return false;
      } else {
        if (isArchived) return false;
        if (_filter != 'all' && c.conversation.kind != _filter) {
          return false;
        }
      }
      final title = c.conversation.kind == 'direct'
          ? (c.character?.name ?? '')
          : c.conversation.name;
      return title.toLowerCase().contains(_search.toLowerCase());
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(tr(lang, 'appTitle'),
            style: const TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          IconButton(
            tooltip: tr(lang, 'newCharacter'),
            icon: const Icon(Icons.person_add_outlined),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => CharacterFormScreen(lang: lang),
                ),
              );
              await _refresh();
            },
          ),
          IconButton(
            tooltip: tr(lang, 'newGroup'),
            icon: const Icon(Icons.group_add_outlined),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      GroupFormScreen(lang: lang, characters: _characters),
                ),
              );
              await _refresh();
            },
          ),
          IconButton(
            tooltip: tr(lang, 'settings'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => SettingsScreen(
                    settings: widget.settings,
                    onSettingsChanged: widget.onSettingsChanged,
                    onDataChanged: _refresh,
                  ),
                ),
              );
              await _refresh();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
            child: TextField(
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: tr(lang, 'searchPlaceholder'),
                prefixIcon: const Icon(Icons.search, size: 20),
                filled: true,
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final entry in [
                    ('all', tr(lang, 'filterAll')),
                    ('direct', tr(lang, 'filterDirect')),
                    ('group', tr(lang, 'filterGroups')),
                    if (archivedCount > 0 || _filter == 'archived')
                      (
                        'archived',
                        archivedCount > 0
                            ? '${tr(lang, 'archived')} ($archivedCount)'
                            : tr(lang, 'archived')
                      ),
                  ]) ...[
                    ChoiceChip(
                      label: Text(entry.$2),
                      selected: _filter == entry.$1,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() => _filter = entry.$1),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ),
          Expanded(
            child: filtered.isEmpty && _messageHits.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        _search.trim().isNotEmpty
                            ? tr(lang, 'noResults')
                            : tr(lang, 'noConversations'),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Colors.grey,
                            ),
                      ),
                    ),
                  )
                : RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView(
                      children: [
                        for (final item in filtered) ...[
                          () {
                            final isDirect = item.conversation.kind == 'direct';
                            final title = isDirect
                                ? (item.character?.name ?? '?')
                                : item.conversation.name;
                            final avatar = isDirect
                                ? item.character?.avatarPath
                                : item.conversation.avatarPath;
                            final color = isDirect
                                ? (item.character?.bubbleColor ?? '#6366F1')
                                : '#10B981';
                            return ListTile(
                              leading: SmoothAvatar(
                                name: title,
                                avatarPath: avatar,
                                colorHex: color,
                              ),
                              title: Text(title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                              subtitle: () {
                                final draftText =
                                    DraftStore.get(item.conversation.id).trim();
                                if (draftText.isNotEmpty) {
                                  return Text.rich(
                                    TextSpan(
                                      children: [
                                        TextSpan(
                                          text: '${tr(lang, 'draft')}: ',
                                          style: TextStyle(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .error,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        TextSpan(text: draftText),
                                      ],
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  );
                                }
                                final last = item.lastMessage;
                                if (last == null) {
                                  return Text(
                                    tr(lang, 'noMessagesYet'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  );
                                }
                                final prefix = last.authorKind == 'user'
                                    ? tr(lang, 'you')
                                    : (last.authorNameSnapshot.isNotEmpty
                                        ? last.authorNameSnapshot
                                        : (item.character?.name ?? ''));
                                return Text(
                                  prefix.isNotEmpty
                                      ? '$prefix: ${last.content}'
                                      : last.content,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                );
                              }(),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (item.conversation.pinnedAt != null)
                                    Padding(
                                      padding: const EdgeInsets.only(right: 4),
                                      child: Icon(
                                        Icons.push_pin,
                                        size: 14,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                      ),
                                    ),
                                  Text(
                                    _formatSmartListDate(
                                        item.lastMessage?.createdAt, lang),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(color: Colors.grey),
                                  ),
                                ],
                              ),
                              onLongPress: () => _showConversationMenu(item),
                              onTap: () async {
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ChatScreen(
                                      lang: lang,
                                      summary: item,
                                      characters: _characters,
                                      globalWallpaper:
                                          widget.settings.wallpaper,
                                      showTicks: widget.settings.showTicks,
                                    ),
                                  ),
                                );
                                await _refresh();
                              },
                            );
                          }(),
                        ],
                        if (_search.trim().isNotEmpty &&
                            _messageHits.isNotEmpty) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                            child: Text(
                              tr(lang, 'messagesSection').toUpperCase(),
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: Colors.grey,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                          for (final hit in _messageHits)
                            ListTile(
                              leading: const Icon(Icons.chat_bubble_outline,
                                  size: 20),
                              title: Text(
                                hit.conversationTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 14),
                              ),
                              subtitle: Text(
                                '${hit.message.authorKind == 'user' ? tr(lang, 'you') : hit.message.authorNameSnapshot}: ${hit.message.content}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: Text(
                                _formatSmartListDate(
                                    hit.message.createdAt, lang),
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: Colors.grey),
                              ),
                              onTap: () async {
                                final target = _conversations
                                    .where((c) =>
                                        c.conversation.id == hit.conversationId)
                                    .firstOrNull;
                                if (target == null) return;
                                await Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ChatScreen(
                                      lang: lang,
                                      summary: target,
                                      characters: _characters,
                                      initialScrollToMessageId: hit.message.id,
                                      globalWallpaper:
                                          widget.settings.wallpaper,
                                      showTicks: widget.settings.showTicks,
                                    ),
                                  ),
                                );
                                await _refresh();
                              },
                            ),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        key: const Key('home_fab'),
        onPressed: _showCreateMenu,
        child: const Icon(Icons.add),
      ),
    );
  }
}

class _UpdateDialog extends StatefulWidget {
  final String lang;
  final AppUpdate update;

  const _UpdateDialog({required this.lang, required this.update});

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  StreamSubscription<OtaEvent>? _sub;
  bool _downloading = false;
  String? _status;

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  void _startInstall() {
    setState(() {
      _downloading = true;
      _status = tr(widget.lang, 'downloading');
    });
    _sub = widget.update.install().listen(
      (event) {
        if (!mounted) return;
        switch (event.status) {
          case OtaStatus.DOWNLOADING:
            setState(() {
              _status = '${tr(widget.lang, 'downloading')} ${event.value ?? ''}%';
            });
            break;
          case OtaStatus.INSTALLING:
            setState(() {
              _status = tr(widget.lang, 'installing');
            });
            break;
          case OtaStatus.INSTALLATION_DONE:
            setState(() {
              _downloading = false;
            });
            break;
          case OtaStatus.ALREADY_RUNNING_ERROR:
          case OtaStatus.PERMISSION_NOT_GRANTED_ERROR:
          case OtaStatus.INTERNAL_ERROR:
          case OtaStatus.DOWNLOAD_ERROR:
          case OtaStatus.CHECKSUM_ERROR:
          case OtaStatus.INSTALLATION_ERROR:
          case OtaStatus.CANCELED:
            setState(() {
              _downloading = false;
              _status =
                  '${tr(widget.lang, 'updateFailed')} ${event.status.name} ${event.value ?? ''}'.trim();
            });
            break;
        }
      },
      onError: (e) {
        if (!mounted) return;
        setState(() {
          _downloading = false;
          _status = '${tr(widget.lang, 'updateFailed')} $e';
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.update;
    return AlertDialog(
      title: Text(tr(widget.lang, 'updateAvailable')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${tr(widget.lang, 'updateDescription')} v${u.version} (v${u.currentVersion})',
            ),
            if (u.releaseNotes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                u.releaseNotes,
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
            if (_status != null) ...[
              const SizedBox(height: 12),
              Text(
                _status!,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _downloading ? null : () => Navigator.pop(context),
          child: Text(tr(widget.lang, 'later')),
        ),
        FilledButton(
          onPressed: _downloading ? null : _startInstall,
          child: Text(tr(widget.lang, 'updateNow')),
        ),
      ],
    );
  }
}
