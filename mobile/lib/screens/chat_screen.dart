import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../draft_store.dart';
import '../i18n.dart';
import '../models.dart';
import '../rust_bridge.dart';
import '../widgets/chat_wallpaper.dart';
import '../widgets/formatted_text.dart';
import '../widgets/smooth_avatar.dart';
import 'character_form_screen.dart';
import 'group_form_screen.dart';
import 'profile_screen.dart';

class ChatScreen extends StatefulWidget {
  final String lang;
  final ConversationSummary summary;
  final List<Character> characters;
  final List<Message>? initialMessages;
  final String? initialScrollToMessageId;
  final String globalWallpaper;
  final bool showTicks;

  const ChatScreen({
    super.key,
    required this.lang,
    required this.summary,
    required this.characters,
    this.initialMessages,
    this.initialScrollToMessageId,
    this.globalWallpaper = 'none',
    this.showTicks = false,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final TextEditingController _searchCtrl = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _inputFocusNode = FocusNode();

  late ConversationSummary _summary;
  late List<Character> _characters;
  List<Message> _messages = [];

  String _authorKind = 'user';
  String? _selectedGroupCharId;
  Message? _replyTo;
  Message? _editingMsg;
  static const List<String> _quickEmojis = [
    '😀', '😂', '😅', '😊', '😍', '🥰', '😎', '🤔',
    '😢', '😭', '😡', '😱', '🤯', '🥳', '🙏', '👍',
    '👎', '❤️', '💔', '🔥', '✨', '🎉', '💯', '👀',
    '👏', '🙌', '🤝', '💀', '😴', '🤗', '🫡', '🫠',
    '🫶', '⭐', '⚡', '☕', '🍕', '🎵', '📌', '✅',
  ];

  bool _hasInitialScrolled = false;
  bool _showScrollToBottom = false;
  bool _showEmojiPicker = false;
  bool _showAuthorMenu = false;
  bool _searchOpen = false;
  String _searchQuery = '';
  int _searchMatchIdx = 0;
  int _pinnedIdx = 0;
  final Set<String> _selectedIds = {};
  final Map<String, GlobalKey> _msgKeys = {};
  String? _highlightedMsgId;
  Timer? _highlightTimer;

  void _onScrollChanged() {
    if (!_scrollController.hasClients) return;
    final dist =
        _scrollController.position.maxScrollExtent - _scrollController.offset;
    final show = dist > 160;
    if (show != _showScrollToBottom) {
      setState(() => _showScrollToBottom = show);
    }
  }

  @override
  void initState() {
    super.initState();
    _summary = widget.summary;
    _characters = widget.characters;
    _selectedGroupCharId = _summary.memberIds.isNotEmpty ? _summary.memberIds.first : null;
    _controller.text = DraftStore.get(_summary.conversation.id);
    _scrollController.addListener(_onScrollChanged);
    if (widget.initialMessages != null) {
      _messages = widget.initialMessages!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_hasInitialScrolled) {
          _hasInitialScrolled = true;
          if (widget.initialScrollToMessageId != null) {
            _scrollToMessage(widget.initialScrollToMessageId!);
          } else if (_scrollController.hasClients) {
            _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
          }
        }
      });
    } else {
      _loadMessages();
    }
  }

  @override
  void dispose() {
    _highlightTimer?.cancel();
    _scrollController.removeListener(_onScrollChanged);
    _scrollController.dispose();
    _controller.dispose();
    _searchCtrl.dispose();
    _inputFocusNode.dispose();
    super.dispose();
  }

  void _scrollToMessage(String id) {
    final targetContext = _msgKeys[id]?.currentContext;
    if (targetContext != null) {
      Scrollable.ensureVisible(
        targetContext,
        duration: const Duration(milliseconds: 280),
        alignment: 0.4,
        curve: Curves.easeOut,
      );
    } else {
      final targetIdx = _messages.indexWhere((m) => m.id == id);
      if (targetIdx != -1 && _scrollController.hasClients && _messages.isNotEmpty) {
        final fraction = targetIdx / _messages.length;
        final offset = (fraction * _scrollController.position.maxScrollExtent)
            .clamp(0.0, _scrollController.position.maxScrollExtent);
        _scrollController.animateTo(
          offset,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOut,
        );
      }
    }
    _highlightTimer?.cancel();
    setState(() => _highlightedMsgId = id);
    _highlightTimer = Timer(const Duration(milliseconds: 1400), () {
      if (mounted) {
        setState(() => _highlightedMsgId = null);
      }
    });
  }

  Future<void> _loadMessages() async {
    final msgs = await RustBridge.listMessages(_summary.conversation.id);
    final chars = await RustBridge.listCharacters();
    final convs = await RustBridge.listConversations();
    final updated = convs.where((c) => c.conversation.id == _summary.conversation.id).firstOrNull;
    if (!mounted) return;
    setState(() {
      _messages = msgs;
      _characters = chars;
      if (updated != null) _summary = updated;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_hasInitialScrolled) {
        _hasInitialScrolled = true;
        if (widget.initialScrollToMessageId != null) {
          _scrollToMessage(widget.initialScrollToMessageId!);
          return;
        }
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        }
      } else if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _insertEmoji(String emoji) {
    final text = _controller.text;
    final sel = _controller.selection;
    final start = sel.isValid && sel.start >= 0 ? sel.start : text.length;
    final end = sel.isValid && sel.end >= 0 ? sel.end : text.length;
    final next = text.replaceRange(start, end, emoji);
    _controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
    if (_editingMsg == null) {
      DraftStore.set(_summary.conversation.id, next);
    }
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    if (_editingMsg != null) {
      await RustBridge.editMessage(_editingMsg!.id, text);
      final draft = DraftStore.get(_summary.conversation.id);
      setState(() {
        _editingMsg = null;
        _controller.text = draft;
      });
      await _loadMessages();
      return;
    }

    final isDirect = _summary.conversation.kind == 'direct';
    final charId = isDirect
        ? _summary.character?.id
        : (_authorKind == 'character' ? _selectedGroupCharId : null);

    await RustBridge.sendMessage(
      conversationId: _summary.conversation.id,
      authorKind: _authorKind,
      authorCharacterId: charId,
      content: text,
      replyToMessageId: _replyTo?.id,
    );
    DraftStore.set(_summary.conversation.id, '');
    setState(() {
      _replyTo = null;
      _controller.clear();
    });
    await _loadMessages();
  }

  void _startReply(Message msg) {
    setState(() {
      _editingMsg = null;
      _showAuthorMenu = false;
      _replyTo = msg;
    });
    _inputFocusNode.requestFocus();
  }

  void _startEdit(Message msg) {
    setState(() {
      _replyTo = null;
      _showAuthorMenu = false;
      _editingMsg = msg;
      _controller.text = msg.content;
      _controller.selection =
          TextSelection.collapsed(offset: msg.content.length);
    });
    _inputFocusNode.requestFocus();
  }

  static const List<String> _reactionEmojis = [
    '❤️', '😂', '👍', '🔥', '😮', '😢',
  ];

  void _showMessageActions(Message msg) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final emoji in _reactionEmojis)
                    InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () async {
                        Navigator.pop(ctx);
                        await RustBridge.toggleMessageReaction(msg.id, emoji);
                        await _loadMessages();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: msg.reactions.contains(emoji)
                              ? Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: 0.18)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(emoji, style: const TextStyle(fontSize: 22)),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 8),
            ListTile(
              leading: const Icon(Icons.reply),
              title: Text(tr(widget.lang, 'reply')),
              onTap: () {
                Navigator.pop(ctx);
                _startReply(msg);
              },
            ),
            ListTile(
              leading: const Icon(Icons.copy_outlined),
              title: Text(tr(widget.lang, 'copy')),
              onTap: () async {
                final messenger = ScaffoldMessenger.of(context);
                Navigator.pop(ctx);
                await Clipboard.setData(ClipboardData(text: msg.content));
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(tr(widget.lang, 'copied')),
                    duration: const Duration(seconds: 1),
                  ),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit),
              title: Text(tr(widget.lang, 'edit')),
              onTap: () {
                Navigator.pop(ctx);
                _startEdit(msg);
              },
            ),
            ListTile(
              leading: Icon(msg.pinnedAt != null
                  ? Icons.push_pin_outlined
                  : Icons.push_pin),
              title: Text(tr(widget.lang,
                  msg.pinnedAt != null ? 'unpinMessage' : 'pinMessage')),
              onTap: () async {
                Navigator.pop(ctx);
                await RustBridge.setMessagePinned(
                    msg.id, msg.pinnedAt == null);
                await _loadMessages();
              },
            ),
            ListTile(
              leading: const Icon(Icons.check_box_outlined),
              title: Text(tr(widget.lang, 'selectMessages')),
              onTap: () {
                Navigator.pop(ctx);
                setState(() => _selectedIds.add(msg.id));
              },
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline, color: Colors.redAccent),
              title: Text(tr(widget.lang, 'delete'),
                  style: const TextStyle(color: Colors.redAccent)),
              onTap: () async {
                Navigator.pop(ctx);
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (dCtx) => AlertDialog(
                    title: Text(tr(widget.lang, 'deleteMessage')),
                    content: Text(tr(widget.lang, 'confirmDeleteMessage')),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dCtx, false),
                        child: Text(tr(widget.lang, 'cancel')),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(dCtx, true),
                        child: Text(
                          tr(widget.lang, 'delete'),
                          style: const TextStyle(color: Colors.redAccent),
                        ),
                      ),
                    ],
                  ),
                );
                if (ok == true) {
                  await RustBridge.deleteMessage(msg.id);
                  await _loadMessages();
                }
              },
            ),
          ],
          ),
        ),
      ),
    );
  }

  bool _isSameDay(int aMs, int bMs) {
    final a = DateTime.fromMillisecondsSinceEpoch(aMs);
    final b = DateTime.fromMillisecondsSinceEpoch(bMs);
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _formatDatePill(int ms, String lang) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final yesterdayStart = todayStart.subtract(const Duration(days: 1));
    final msgStart = DateTime(dt.year, dt.month, dt.day);
    if (msgStart == todayStart) return tr(lang, 'today');
    if (msgStart == yesterdayStart) return tr(lang, 'yesterday');
    const monthsEn = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    const monthsPt = [
      'jan.', 'fev.', 'mar.', 'abr.', 'mai.', 'jun.',
      'jul.', 'ago.', 'set.', 'out.', 'nov.', 'dez.',
    ];
    final mName = (lang == 'pt' ? monthsPt : monthsEn)[dt.month - 1];
    final base = lang == 'pt' ? '${dt.day} de $mName' : '$mName ${dt.day}';
    return dt.year != now.year ? '$base, ${dt.year}' : base;
  }

  @override
  Widget build(BuildContext context) {
    final isDirect = _summary.conversation.kind == 'direct';
    final charMap = {for (final c in _characters) c.id: c};
    final groupMembers = _summary.memberIds
        .map((id) => charMap[id])
        .whereType<Character>()
        .toList();

    final title =
        isDirect ? (_summary.character?.name ?? '?') : _summary.conversation.name;
    final avatar =
        isDirect ? _summary.character?.avatarPath : _summary.conversation.avatarPath;
    final colorHex =
        isDirect ? (_summary.character?.bubbleColor ?? '#6366F1') : '#10B981';

    final msgMap = {for (final m in _messages) m.id: m};

    return Scaffold(
      appBar: _selectedIds.isNotEmpty
          ? AppBar(
              leading: IconButton(
                icon: const Icon(Icons.close),
                onPressed: () => setState(() => _selectedIds.clear()),
              ),
              title: Text(
                  '${_selectedIds.length} ${tr(widget.lang, 'selectedCount')}'),
              actions: [
                IconButton(
                  tooltip: tr(widget.lang, 'copy'),
                  icon: const Icon(Icons.copy_outlined),
                  onPressed: () async {
                    final joined = _messages
                        .where((m) => _selectedIds.contains(m.id))
                        .map((m) => m.content)
                        .join('\n');
                    final messenger = ScaffoldMessenger.of(context);
                    setState(() => _selectedIds.clear());
                    await Clipboard.setData(ClipboardData(text: joined));
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(tr(widget.lang, 'copied')),
                        duration: const Duration(seconds: 1),
                      ),
                    );
                  },
                ),
                IconButton(
                  tooltip: tr(widget.lang, 'delete'),
                  icon: const Icon(Icons.delete_outline,
                      color: Colors.redAccent),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (dCtx) => AlertDialog(
                        title: Text(tr(widget.lang, 'deleteMessage')),
                        content: Text(tr(widget.lang, 'confirmDeleteSelected')),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dCtx, false),
                            child: Text(tr(widget.lang, 'cancel')),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(dCtx, true),
                            child: Text(
                              tr(widget.lang, 'delete'),
                              style: const TextStyle(color: Colors.redAccent),
                            ),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) {
                      final ids = _selectedIds.toList();
                      setState(() => _selectedIds.clear());
                      for (final id in ids) {
                        await RustBridge.deleteMessage(id);
                      }
                      await _loadMessages();
                    }
                  },
                ),
              ],
            )
          : AppBar(
        titleSpacing: 0,
        title: InkWell(
          onTap: () async {
            final res = await Navigator.push<String>(
              context,
              MaterialPageRoute(
                builder: (_) => ProfileScreen(
                  lang: widget.lang,
                  summary: _summary,
                  characters: _characters,
                ),
              ),
            );
            if (!mounted) return;
            if (res == 'deleted') {
              Navigator.pop(context);
              return;
            }
            await _loadMessages();
          },
          child: Row(
            children: [
              SmoothAvatar(
                name: title,
                avatarPath: avatar,
                colorHex: colorHex,
                radius: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600)),
                    if (!isDirect)
                      Text(
                        '${groupMembers.length} ${tr(widget.lang, 'membersCount')}',
                        style: const TextStyle(fontSize: 12, color: Colors.grey),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: tr(widget.lang, 'searchInChat'),
            icon: const Icon(Icons.search),
            onPressed: () {
              setState(() {
                _searchOpen = !_searchOpen;
                if (!_searchOpen) {
                  _searchQuery = '';
                  _searchCtrl.clear();
                }
              });
            },
          ),
          IconButton(
            icon: const Icon(Icons.tune),
            onPressed: () async {
              if (isDirect && _summary.character != null) {
                final deleted = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CharacterFormScreen(
                      lang: widget.lang,
                      editing: _summary.character,
                    ),
                  ),
                );
                if (deleted == true) {
                  if (mounted) Navigator.pop(context);
                  return;
                }
              } else {
                final deleted = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => GroupFormScreen(
                      lang: widget.lang,
                      characters: _characters,
                      editing: _summary,
                    ),
                  ),
                );
                if (deleted == true) {
                  if (mounted) Navigator.pop(context);
                  return;
                }
              }
              await _loadMessages();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (_searchOpen)
            () {
              final q = _searchQuery.trim().toLowerCase();
              final matches = q.isEmpty
                  ? <Message>[]
                  : _messages
                      .where((m) => m.content.toLowerCase().contains(q))
                      .toList();
              final safeIdx = matches.isEmpty
                  ? 0
                  : _searchMatchIdx.clamp(0, matches.length - 1);
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        autofocus: true,
                        decoration: InputDecoration(
                          hintText: tr(widget.lang, 'searchInChat'),
                          isDense: true,
                          border: InputBorder.none,
                        ),
                        onChanged: (val) {
                          final nq = val.trim().toLowerCase();
                          final hits = nq.isEmpty
                              ? <Message>[]
                              : _messages
                                  .where((m) =>
                                      m.content.toLowerCase().contains(nq))
                                  .toList();
                          setState(() {
                            _searchQuery = val;
                            _searchMatchIdx =
                                hits.isEmpty ? 0 : hits.length - 1;
                          });
                          if (hits.isNotEmpty) {
                            _scrollToMessage(hits.last.id);
                          }
                        },
                      ),
                    ),
                    Text(
                      matches.isNotEmpty
                          ? '${safeIdx + 1}/${matches.length}'
                          : (q.isNotEmpty ? tr(widget.lang, 'noResults') : '0/0'),
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    IconButton(
                      icon: const Icon(Icons.keyboard_arrow_up),
                      onPressed: matches.isEmpty
                          ? null
                          : () {
                              final next =
                                  (safeIdx - 1 + matches.length) % matches.length;
                              setState(() => _searchMatchIdx = next);
                              _scrollToMessage(matches[next].id);
                            },
                    ),
                    IconButton(
                      icon: const Icon(Icons.keyboard_arrow_down),
                      onPressed: matches.isEmpty
                          ? null
                          : () {
                              final next = (safeIdx + 1) % matches.length;
                              setState(() => _searchMatchIdx = next);
                              _scrollToMessage(matches[next].id);
                            },
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () {
                        setState(() {
                          _searchOpen = false;
                          _searchQuery = '';
                          _searchCtrl.clear();
                        });
                      },
                    ),
                  ],
                ),
              );
            }(),
          () {
            final pinnedMessages = _messages
                .where((m) => m.pinnedAt != null)
                .toList()
              ..sort((a, b) => (b.pinnedAt ?? 0).compareTo(a.pinnedAt ?? 0));
            if (pinnedMessages.isEmpty) return const SizedBox.shrink();
            final safePinnedIdx = _pinnedIdx % pinnedMessages.length;
            final activePinned = pinnedMessages[safePinnedIdx];
            return InkWell(
              onTap: () {
                _scrollToMessage(activePinned.id);
                if (pinnedMessages.length > 1) {
                  setState(() {
                    _pinnedIdx = (_pinnedIdx + 1) % pinnedMessages.length;
                  });
                }
              },
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .primaryContainer
                      .withValues(alpha: 0.35),
                  border: Border(
                    bottom: BorderSide(
                      color: Theme.of(context).dividerColor.withValues(alpha: 0.4),
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(Icons.push_pin,
                        size: 16,
                        color: Theme.of(context).colorScheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pinnedMessages.length > 1
                                ? '${tr(widget.lang, 'pinnedMessage')} (${safePinnedIdx + 1}/${pinnedMessages.length})'
                                : tr(widget.lang, 'pinnedMessage'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                          Text(
                            activePinned.content,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: tr(widget.lang, 'unpinMessage'),
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () async {
                        await RustBridge.setMessagePinned(
                            activePinned.id, false);
                        await _loadMessages();
                      },
                    ),
                  ],
                ),
              ),
            );
          }(),
          Expanded(
            child: ChatWallpaperBackground(
              wallpaper: (_summary.conversation.wallpaper != null &&
                      _summary.conversation.wallpaper!.isNotEmpty)
                  ? _summary.conversation.wallpaper!
                  : widget.globalWallpaper,
              child: Stack(
              children: [
                ListView.builder(
                  controller: _scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              itemCount: _messages.length,
              itemBuilder: (context, idx) {
                final msg = _messages[idx];
                final isUser = msg.authorKind == 'user';
                bool sameAuthor(Message? other) =>
                    other != null &&
                    other.authorKind == msg.authorKind &&
                    other.authorCharacterId == msg.authorCharacterId &&
                    other.authorNameSnapshot == msg.authorNameSnapshot &&
                    _isSameDay(other.createdAt, msg.createdAt) &&
                    (other.createdAt - msg.createdAt).abs() <= 5 * 60 * 1000;

                final isFirstInGroup =
                    idx == 0 || !sameAuthor(_messages[idx - 1]);
                final isLastInGroup = idx == _messages.length - 1 ||
                    !sameAuthor(_messages[idx + 1]);

                final authorChar = msg.authorCharacterId != null
                    ? charMap[msg.authorCharacterId!]
                    : null;
                final authorName = isUser
                    ? tr(widget.lang, 'you')
                    : (authorChar?.name ??
                        (msg.authorNameSnapshot.isNotEmpty
                            ? msg.authorNameSnapshot
                            : tr(widget.lang, 'removedCharacter')));
                final nameColor =
                    parseHexColor(authorChar?.bubbleColor ?? '#A1A1AA');

                final isDark = Theme.of(context).brightness == Brightness.dark;
                final bubbleColor = isUser
                    ? const Color(0xFF4F46E5)
                    : (isDark
                        ? const Color(0xFF27272A)
                        : const Color(0xFFE4E4E7));
                final textColor = isUser
                    ? Colors.white
                    : (isDark ? Colors.white : const Color(0xFF18181B));
                final metaColor = isUser
                    ? Colors.white70
                    : (isDark ? Colors.white60 : Colors.black54);

                final quoted = msg.replyToMessageId != null
                    ? msgMap[msg.replyToMessageId!]
                    : null;
                final isShortInline = quoted == null &&
                    msg.content.length <= 28 &&
                    !msg.content.contains('\n');

                final dt = DateTime.fromMillisecondsSinceEpoch(msg.createdAt);
                final timeStr =
                    '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

                final borderRadius = BorderRadius.only(
                  topLeft: const Radius.circular(18),
                  topRight: const Radius.circular(18),
                  bottomLeft:
                      Radius.circular(!isUser && isLastInGroup ? 4 : 18),
                  bottomRight:
                      Radius.circular(isUser && isLastInGroup ? 4 : 18),
                );

                final showDatePill =
                    idx == 0 || !_isSameDay(_messages[idx - 1].createdAt, msg.createdAt);

                final isSelected = _selectedIds.contains(msg.id);
                final msgWidget = GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _selectedIds.isNotEmpty
                      ? () => setState(() {
                            if (isSelected) {
                              _selectedIds.remove(msg.id);
                            } else {
                              _selectedIds.add(msg.id);
                            }
                          })
                      : null,
                  child: Container(
                    decoration: isSelected
                        ? BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .primary
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(14),
                          )
                        : null,
                    padding: EdgeInsets.only(
                      top: (isFirstInGroup && !showDatePill)
                          ? (idx == 0 ? 0 : 12)
                          : 3,
                    ),
                  child: _SwipeToReply(
                    onReply: () => _startReply(msg),
                    child: Align(
                      alignment:
                          isUser ? Alignment.centerRight : Alignment.centerLeft,
                    child: GestureDetector(
                      onLongPress: () => _showMessageActions(msg),
                      child: Container(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.78,
                        ),
                        child: Column(
                          crossAxisAlignment: isUser
                              ? CrossAxisAlignment.end
                              : CrossAxisAlignment.start,
                          children: [
                            if (!isDirect && !isUser && isFirstInGroup)
                              Padding(
                                padding:
                                    const EdgeInsets.only(left: 38, bottom: 3),
                                child: Text(
                                  authorName,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: nameColor,
                                  ),
                                ),
                              ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                if (!isDirect && !isUser) ...[
                                  if (isLastInGroup)
                                    GestureDetector(
                                      onTap: () => showAvatarLightbox(
                                        context,
                                        name: authorName,
                                        avatarPath: authorChar?.avatarPath,
                                        colorHex:
                                            authorChar?.bubbleColor ?? '#6366F1',
                                      ),
                                      child: SmoothAvatar(
                                        name: authorName,
                                        avatarPath: authorChar?.avatarPath,
                                        colorHex:
                                            authorChar?.bubbleColor ?? '#6366F1',
                                        radius: 14,
                                      ),
                                    )
                                  else
                                    const SizedBox(width: 28),
                                  const SizedBox(width: 8),
                                ],
                                Flexible(
                                  child: AnimatedContainer(
                                    key: _msgKeys.putIfAbsent(
                                        msg.id, () => GlobalKey()),
                                    duration: const Duration(milliseconds: 250),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 9),
                                    decoration: BoxDecoration(
                                      color: bubbleColor,
                                      borderRadius: borderRadius,
                                      border: _highlightedMsgId == msg.id
                                          ? Border.all(
                                              color: const Color(0xFF818CF8),
                                              width: 2,
                                            )
                                          : null,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (quoted != null)
                                          GestureDetector(
                                            onTap: () =>
                                                _scrollToMessage(quoted.id),
                                            child: Container(
                                              margin:
                                                  const EdgeInsets.only(bottom: 6),
                                              padding:
                                                  const EdgeInsets.only(left: 8),
                                              decoration: BoxDecoration(
                                                border: Border(
                                                  left: BorderSide(
                                                    color: isUser
                                                        ? Colors.white54
                                                        : const Color(0xFF6366F1),
                                                    width: 2,
                                                  ),
                                                ),
                                              ),
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    quoted.authorKind == 'user'
                                                        ? tr(widget.lang, 'you')
                                                        : (charMap[quoted
                                                                    .authorCharacterId]
                                                                ?.name ??
                                                            (quoted.authorNameSnapshot
                                                                    .isNotEmpty
                                                                ? quoted
                                                                    .authorNameSnapshot
                                                                : tr(widget.lang,
                                                                    'removedCharacter'))),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      color: isUser
                                                          ? Colors.white
                                                          : nameColor,
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                  Text(
                                                    quoted.content,
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                        color: metaColor,
                                                        fontSize: 12),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        if (isShortInline)
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            crossAxisAlignment:
                                                CrossAxisAlignment.end,
                                            children: [
                                              Flexible(
                                                child: FormattedMessageText(
                                                  text: msg.content,
                                                  style: TextStyle(
                                                      color: textColor,
                                                      fontSize: 15),
                                                  linkColor: isUser
                                                      ? Colors.white
                                                      : const Color(0xFF6366F1),
                                                  codeBgColor: isUser
                                                      ? Colors.white24
                                                      : Colors.black12,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              if (msg.pinnedAt != null)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                          right: 4),
                                                  child: Icon(
                                                    Icons.push_pin,
                                                    size: 10,
                                                    color: metaColor,
                                                  ),
                                                ),
                                              if (msg.editedAt != null)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                          right: 4),
                                                  child: Text(
                                                    tr(widget.lang, 'edited'),
                                                    style: TextStyle(
                                                        color: metaColor,
                                                        fontSize: 10),
                                                  ),
                                                ),
                                              Text(
                                                timeStr,
                                                style: TextStyle(
                                                    color: metaColor,
                                                    fontSize: 10),
                                              ),
                                              if (widget.showTicks && isUser) ...[
                                                const SizedBox(width: 3),
                                                const Icon(
                                                  Icons.done_all,
                                                  size: 13,
                                                  color: Colors.lightBlueAccent,
                                                ),
                                              ],
                                            ],
                                          )
                                        else
                                          IntrinsicWidth(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                FormattedMessageText(
                                                  text: msg.content,
                                                  style: TextStyle(
                                                      color: textColor,
                                                      fontSize: 15),
                                                  linkColor: isUser
                                                      ? Colors.white
                                                      : const Color(0xFF6366F1),
                                                  codeBgColor: isUser
                                                      ? Colors.white24
                                                      : Colors.black12,
                                                ),
                                                const SizedBox(height: 4),
                                                Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.end,
                                                  children: [
                                                    if (msg.pinnedAt != null)
                                                      Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(right: 4),
                                                        child: Icon(
                                                          Icons.push_pin,
                                                          size: 10,
                                                          color: metaColor,
                                                        ),
                                                      ),
                                                    if (msg.editedAt != null)
                                                      Padding(
                                                        padding:
                                                            const EdgeInsets
                                                                .only(right: 6),
                                                        child: Text(
                                                          tr(widget.lang,
                                                              'edited'),
                                                          style: TextStyle(
                                                              color: metaColor,
                                                              fontSize: 10),
                                                        ),
                                                      ),
                                                    Text(
                                                      timeStr,
                                                      style: TextStyle(
                                                          color: metaColor,
                                                          fontSize: 10),
                                                    ),
                                                    if (widget.showTicks &&
                                                        isUser) ...[
                                                      const SizedBox(width: 3),
                                                      const Icon(
                                                        Icons.done_all,
                                                        size: 13,
                                                        color: Colors
                                                            .lightBlueAccent,
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (msg.reactions.isNotEmpty)
                              Padding(
                                padding: EdgeInsets.only(
                                  top: 4,
                                  left: (!isDirect && !isUser) ? 36 : 0,
                                ),
                                child: Wrap(
                                  spacing: 4,
                                  runSpacing: 4,
                                  children: [
                                    for (final emoji in msg.reactions)
                                      GestureDetector(
                                        onTap: () async {
                                          await RustBridge
                                              .toggleMessageReaction(
                                                  msg.id, emoji);
                                          await _loadMessages();
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .surfaceContainerHighest,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            border: Border.all(
                                              color: Theme.of(context)
                                                  .dividerColor
                                                  .withValues(alpha: 0.4),
                                            ),
                                          ),
                                          child: Text(emoji,
                                              style: const TextStyle(
                                                  fontSize: 13)),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                ),
                );
                if (!showDatePill) return msgWidget;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: idx == 0 ? 2 : 12, bottom: 8),
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            _formatDatePill(msg.createdAt, widget.lang),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white70 : Colors.black54,
                            ),
                          ),
                        ),
                      ),
                    ),
                    msgWidget,
                  ],
                );
              },
            ),
                if (_showScrollToBottom)
                  Positioned(
                    right: 14,
                    bottom: 14,
                    child: FloatingActionButton.small(
                      heroTag: 'chat_scroll_bottom',
                      onPressed: () {
                        if (_scrollController.hasClients) {
                          _scrollController.animateTo(
                            _scrollController.position.maxScrollExtent,
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeOut,
                          );
                        }
                      },
                      child: const Icon(Icons.arrow_downward),
                    ),
                  ),
              ],
            ),
            ),
          ),

          // Reply / Edit Banner
          if (_replyTo != null || _editingMsg != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_editingMsg != null ? tr(widget.lang, 'editingMessage') : tr(widget.lang, 'replyingTo')}: ${(_editingMsg ?? _replyTo)!.content}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () {
                      setState(() {
                        _replyTo = null;
                        if (_editingMsg != null) {
                          _editingMsg = null;
                          _controller.text =
                              DraftStore.get(_summary.conversation.id);
                        }
                      });
                    },
                  ),
                ],
              ),
            ),

          // Inline group speaker picker (avoids pushing a PopupMenuRoute that dismisses the keyboard)
          if (!isDirect && _editingMsg == null && _showAuthorMenu)
            Material(
              key: const Key('group_author_picker'),
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color:
                          Theme.of(context).dividerColor.withValues(alpha: 0.35),
                    ),
                  ),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Row(
                    children: [
                      for (final option in [
                        (
                          isUser: true,
                          id: null,
                          name: tr(widget.lang, 'you'),
                          avatarPath: null,
                          colorHex: '#4F46E5',
                          selected: _authorKind == 'user',
                        ),
                        ...groupMembers.map(
                          (m) => (
                            isUser: false,
                            id: m.id,
                            name: m.name,
                            avatarPath: m.avatarPath,
                            colorHex: m.bubbleColor,
                            selected: _authorKind == 'character' &&
                                _selectedGroupCharId == m.id,
                          ),
                        ),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: InkWell(
                            canRequestFocus: false,
                            borderRadius: BorderRadius.circular(999),
                            onTap: () {
                              setState(() {
                                if (option.isUser) {
                                  _authorKind = 'user';
                                } else {
                                  _authorKind = 'character';
                                  _selectedGroupCharId = option.id;
                                }
                                _showAuthorMenu = false;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
                              decoration: BoxDecoration(
                                color: option.selected
                                    ? Theme.of(context)
                                        .colorScheme
                                        .primaryContainer
                                    : Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(999),
                                border: option.selected
                                    ? Border.all(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                        width: 1.2,
                                      )
                                    : null,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SmoothAvatar(
                                    name: option.name,
                                    avatarPath: option.avatarPath,
                                    colorHex: option.colorHex,
                                    radius: 13,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    option.name,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: option.selected
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),

          // Input bar
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (_editingMsg == null) ...[
                    () {
                      final activeChar = isDirect
                          ? _summary.character
                          : groupMembers
                              .where((m) => m.id == _selectedGroupCharId)
                              .firstOrNull;
                      final activeName = _authorKind == 'user'
                          ? tr(widget.lang, 'you')
                          : (activeChar?.name ?? '?');
                      final activeAvatar =
                          _authorKind == 'user' ? null : activeChar?.avatarPath;
                      final activeColorHex = _authorKind == 'user'
                          ? '#4F46E5'
                          : (activeChar?.bubbleColor ?? '#6366F1');

                      Widget speakerChip(IconData badgeIcon) => Padding(
                            padding: const EdgeInsets.all(2),
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                SmoothAvatar(
                                  name: activeName,
                                  avatarPath: activeAvatar,
                                  colorHex: activeColorHex,
                                  radius: 17,
                                ),
                                Positioned(
                                  right: -2,
                                  bottom: -2,
                                  child: Container(
                                    padding: const EdgeInsets.all(2),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .surface,
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(badgeIcon, size: 11),
                                  ),
                                ),
                              ],
                            ),
                          );

                      if (isDirect) {
                        return Tooltip(
                          message:
                              '${tr(widget.lang, 'switchSpeaker')}: $activeName',
                          child: InkWell(
                            key: const Key('author_selector_button'),
                            canRequestFocus: false,
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => setState(() {
                              _authorKind = _authorKind == 'user'
                                  ? 'character'
                                  : 'user';
                            }),
                            child: speakerChip(Icons.swap_horiz),
                          ),
                        );
                      }

                      return Tooltip(
                        message:
                            '${tr(widget.lang, 'speakingAs')}: $activeName',
                        child: InkWell(
                          key: const Key('author_selector_button'),
                          canRequestFocus: false,
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => setState(() {
                            _showAuthorMenu = !_showAuthorMenu;
                            if (_showAuthorMenu) {
                              _showEmojiPicker = false;
                            }
                          }),
                          child: speakerChip(
                            _showAuthorMenu
                                ? Icons.expand_less
                                : Icons.expand_more,
                          ),
                        ),
                      );
                    }(),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      focusNode: _inputFocusNode,
                      onTap: () {
                        if (_showEmojiPicker || _showAuthorMenu) {
                          setState(() {
                            _showEmojiPicker = false;
                            _showAuthorMenu = false;
                          });
                        }
                      },
                      onChanged: (val) {
                        if (_editingMsg == null) {
                          DraftStore.set(_summary.conversation.id, val);
                        }
                      },
                      minLines: 1,
                      maxLines: 5,
                      keyboardType: TextInputType.multiline,
                      textInputAction: TextInputAction.newline,
                      decoration: InputDecoration(
                        hintText: tr(widget.lang, 'typeMessage'),
                        filled: true,
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(24),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: tr(widget.lang, 'emoji'),
                    icon: Icon(_showEmojiPicker
                        ? Icons.keyboard_outlined
                        : Icons.emoji_emotions_outlined),
                    onPressed: () {
                      setState(() {
                        _showEmojiPicker = !_showEmojiPicker;
                        if (_showEmojiPicker) {
                          _showAuthorMenu = false;
                        }
                      });
                    },
                  ),
                  IconButton.filled(
                    icon: Icon(_editingMsg != null ? Icons.check : Icons.send),
                    onPressed: _send,
                  ),
                ],
              ),
            ),
          ),
          if (_showEmojiPicker)
            SizedBox(
              height: 196,
              child: Material(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                child: GridView.count(
                  crossAxisCount: 8,
                  padding: const EdgeInsets.all(8),
                  children: _quickEmojis
                      .map(
                        (e) => InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => _insertEmoji(e),
                          child: Center(
                            child: Text(e, style: const TextStyle(fontSize: 22)),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SwipeToReply extends StatefulWidget {
  final VoidCallback onReply;
  final Widget child;

  const _SwipeToReply({required this.onReply, required this.child});

  @override
  State<_SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<_SwipeToReply>
    with SingleTickerProviderStateMixin {
  static const double _triggerThreshold = 42.0;
  static const double _maxOffset = 64.0;

  double _dragOffset = 0.0;
  bool _triggeredHaptic = false;
  late final AnimationController _resetController;
  Animation<double>? _resetAnim;

  @override
  void initState() {
    super.initState();
    _resetController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    )..addListener(() {
        if (_resetAnim != null) {
          setState(() => _dragOffset = _resetAnim!.value);
        }
      });
  }

  @override
  void dispose() {
    _resetController.dispose();
    super.dispose();
  }

  void _snapBack() {
    final shouldReply = _dragOffset >= _triggerThreshold;
    _resetAnim = Tween<double>(begin: _dragOffset, end: 0.0).animate(
      CurvedAnimation(parent: _resetController, curve: Curves.easeOutCubic),
    );
    _resetController.forward(from: 0.0);
    _triggeredHaptic = false;
    if (shouldReply) {
      widget.onReply();
    }
  }

  @override
  Widget build(BuildContext context) {
    final progress = (_dragOffset / _triggerThreshold).clamp(0.0, 1.0);
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onHorizontalDragUpdate: (details) {
        if (details.delta.dx > 0 || _dragOffset > 0) {
          _resetController.stop();
          final next = (_dragOffset + details.delta.dx).clamp(0.0, _maxOffset);
          if (next >= _triggerThreshold && !_triggeredHaptic) {
            _triggeredHaptic = true;
            HapticFeedback.lightImpact();
          }
          setState(() => _dragOffset = next);
        }
      },
      onHorizontalDragEnd: (_) => _snapBack(),
      onHorizontalDragCancel: _snapBack,
      child: Stack(
        alignment: Alignment.centerLeft,
        children: [
          if (_dragOffset > 2)
            Opacity(
              opacity: progress,
              child: Transform.scale(
                scale: 0.6 + 0.4 * progress,
                child: Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.reply,
                      size: 18,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              ),
            ),
          Transform.translate(
            offset: Offset(_dragOffset, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}
