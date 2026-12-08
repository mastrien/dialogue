import React, { useEffect, useRef, useState } from "react";
import { AnimatePresence, motion } from "motion/react";
import {
  ArrowDown,
  ArrowLeftRight,
  Check,
  CheckCheck,
  CheckSquare,
  ChevronDown,
  ChevronUp,
  Copy,
  Pencil,
  Pin,
  PinOff,
  Reply,
  Search,
  Send,
  SlidersHorizontal,
  Smile,
  Trash2,
  X,
} from "lucide-react";
import type { Character, ConversationSummary, Message } from "@/types";
import { t, type Language } from "@/i18n";
import {
  SmoothAvatar,
  SmoothButton,
  SmoothModal,
  springTransition,
} from "./smoothui/Primitives";
import { cn } from "@/lib/utils";
import { api } from "@/api";
import { renderFormattedMessage } from "@/lib/formatMessage";
import { getWallpaperStyle } from "@/lib/wallpaper";
import { AvatarLightbox } from "./AvatarLightbox";
import { ProfileModal } from "./ProfileModal";

const REACTION_EMOJIS = ["❤️", "😂", "👍", "🔥", "😮", "😢"];

const QUICK_EMOJIS = [
  "😀", "😂", "😅", "😊", "😍", "🥰", "😎", "🤔",
  "😢", "😭", "😡", "😱", "🤯", "🥳", "🙏", "👍",
  "👎", "❤️", "💔", "🔥", "✨", "🎉", "💯", "👀",
  "👏", "🙌", "🤝", "💀", "😴", "🤗", "🫡", "🫠",
  "🫶", "⭐", "⚡", "☕", "🍕", "🎵", "📌", "✅",
];

interface ChatViewProps {
  lang: Language;
  summary: ConversationSummary;
  characters: Character[];
  messages: Message[];
  onSendMessage: (params: {
    authorKind: "user" | "character";
    authorCharacterId: string | null;
    content: string;
    replyToMessageId: string | null;
  }) => Promise<void>;
  onEditMessage: (messageId: string, newContent: string) => Promise<void>;
  onDeleteMessage: (messageId: string) => Promise<void>;
  onToggleReaction: (messageId: string, emoji: string) => Promise<void>;
  onTogglePinMessage: (messageId: string, pinned: boolean) => Promise<void>;
  onChangeWallpaper: (wallpaper: string) => Promise<void>;
  onEditHeader: () => void;
  draft: string;
  onDraftChange: (text: string) => void;
  isDark?: boolean;
  globalWallpaper?: string;
  showTicks?: boolean;
  jumpToMessage?: { id: string; nonce: number } | null;
}

export const ChatView: React.FC<ChatViewProps> = ({
  lang,
  summary,
  characters,
  messages,
  onSendMessage,
  onEditMessage,
  onDeleteMessage,
  onToggleReaction,
  onTogglePinMessage,
  onChangeWallpaper,
  onEditHeader,
  draft,
  onDraftChange,
  isDark = true,
  globalWallpaper = "none",
  showTicks = false,
  jumpToMessage,
}) => {
  const isDirect = summary.conversation.kind === "direct";
  const [text, setText] = useState(draft);
  const [authorKind, setAuthorKind] = useState<"user" | "character">("user");
  const [selectedGroupCharId, setSelectedGroupCharId] = useState<string | null>(
    null
  );
  const [replyTo, setReplyTo] = useState<Message | null>(null);
  const [editingMsg, setEditingMsg] = useState<Message | null>(null);
  const [copiedMsgId, setCopiedMsgId] = useState<string | null>(null);
  const [highlightedMsgId, setHighlightedMsgId] = useState<string | null>(null);
  const [pinnedIdx, setPinnedIdx] = useState(0);
  const [showScrollBottom, setShowScrollBottom] = useState(false);
  const [emojiOpen, setEmojiOpen] = useState(false);
  const [authorMenuOpen, setAuthorMenuOpen] = useState(false);
  const [deletingMsg, setDeletingMsg] = useState<Message | null>(null);
  const [searchOpen, setSearchOpen] = useState(false);
  const [searchQuery, setSearchQuery] = useState("");
  const [searchMatchIdx, setSearchMatchIdx] = useState(0);
  const [selectedIds, setSelectedIds] = useState<Set<string>>(new Set());
  const [deletingSelected, setDeletingSelected] = useState(false);
  const [profileOpen, setProfileOpen] = useState(false);
  const [lightbox, setLightbox] = useState<{
    name: string;
    avatarPath?: string | null;
    color: string;
  } | null>(null);
  const [contextMenu, setContextMenu] = useState<{
    x: number;
    y: number;
    msg: Message;
  } | null>(null);
  const [swipe, setSwipe] = useState<{ id: string; offset: number } | null>(null);
  const swipeStartRef = useRef<{
    id: string;
    x: number;
    y: number;
    active: boolean;
  } | null>(null);
  const copiedTimerRef = useRef<number | null>(null);
  const highlightTimerRef = useRef<number | null>(null);
  const msgRefs = useRef<Map<string, HTMLDivElement>>(new Map());
  const bottomRef = useRef<HTMLDivElement>(null);
  const scrollContainerRef = useRef<HTMLDivElement>(null);
  const textareaRef = useRef<HTMLTextAreaElement>(null);
  const needsInstantScrollRef = useRef(true);
  const handledJumpNonceRef = useRef<number | null>(null);

  useEffect(() => {
    return () => {
      if (copiedTimerRef.current !== null) {
        window.clearTimeout(copiedTimerRef.current);
      }
      if (highlightTimerRef.current !== null) {
        window.clearTimeout(highlightTimerRef.current);
      }
    };
  }, []);

  useEffect(() => {
    setAuthorKind("user");
    setSelectedGroupCharId(summary.member_ids[0] ?? null);
    setReplyTo(null);
    setEditingMsg(null);
    setText(draft);
    setHighlightedMsgId(null);
    setPinnedIdx(0);
    setShowScrollBottom(false);
    setEmojiOpen(false);
    setAuthorMenuOpen(false);
    setDeletingMsg(null);
    setSearchOpen(false);
    setSearchQuery("");
    setSearchMatchIdx(0);
    setSelectedIds(new Set());
    setDeletingSelected(false);
    setProfileOpen(false);
    setLightbox(null);
    setContextMenu(null);
    setSwipe(null);
    swipeStartRef.current = null;
    needsInstantScrollRef.current = true;
  }, [summary.conversation.id]);

  useEffect(() => {
    if (
      jumpToMessage &&
      jumpToMessage.nonce !== handledJumpNonceRef.current &&
      messages.some((m) => m.id === jumpToMessage.id)
    ) {
      handledJumpNonceRef.current = jumpToMessage.nonce;
      needsInstantScrollRef.current = false;
      window.requestAnimationFrame(() => scrollToMessage(jumpToMessage.id));
      return;
    }
    if (needsInstantScrollRef.current) {
      const container = scrollContainerRef.current;
      if (
        container &&
        messages.length > 0 &&
        messages[0].conversation_id === summary.conversation.id
      ) {
        container.scrollTop = container.scrollHeight;
        needsInstantScrollRef.current = false;
      }
      return;
    }
    bottomRef.current?.scrollIntoView({ behavior: "smooth" });
  }, [messages, summary.conversation.id, jumpToMessage]);

  useEffect(() => {
    const el = textareaRef.current;
    if (!el) return;
    el.style.height = "auto";
    el.style.height = `${Math.min(el.scrollHeight, 128)}px`;
  }, [text]);

  const charMap = new Map(characters.map((c) => [c.id, c]));
  const groupMembers = summary.member_ids
    .map((id) => charMap.get(id))
    .filter((c): c is Character => Boolean(c));

  const headerTitle = isDirect
    ? summary.character?.name ?? "?"
    : summary.conversation.name;
  const headerSubtitle = isDirect
    ? summary.character?.description ?? ""
    : `${groupMembers.length} ${t(lang, "groupMembersCount")}`;
  const headerAvatar = isDirect
    ? summary.character?.avatar_path
    : summary.conversation.avatar_path;
  const headerColor = isDirect
    ? summary.character?.bubble_color ?? "#6366F1"
    : "#10B981";

  const submitMessage = async () => {
    const trimmed = text.trim();
    if (!trimmed) return;

    if (editingMsg) {
      await onEditMessage(editingMsg.id, trimmed);
      setEditingMsg(null);
      setText(draft);
      return;
    }

    const charId = isDirect
      ? summary.character?.id ?? null
      : authorKind === "character"
      ? selectedGroupCharId
      : null;

    await onSendMessage({
      authorKind,
      authorCharacterId: charId,
      content: trimmed,
      replyToMessageId: replyTo?.id ?? null,
    });
    setText("");
    onDraftChange("");
    setReplyTo(null);
  };

  const focusInput = () => {
    window.requestAnimationFrame(() => {
      const el = textareaRef.current;
      if (!el) return;
      el.focus();
      const len = el.value.length;
      el.setSelectionRange(len, len);
    });
  };

  const startReply = (msg: Message) => {
    setEditingMsg(null);
    setReplyTo(msg);
    focusInput();
  };

  const startEdit = (msg: Message) => {
    setReplyTo(null);
    setEditingMsg(msg);
    setText(msg.content);
    focusInput();
  };

  const updateComposerText = (next: string) => {
    setText(next);
    if (!editingMsg) {
      onDraftChange(next);
    }
  };

  const cancelComposerMode = () => {
    setEmojiOpen(false);
    setAuthorMenuOpen(false);
    setDeletingMsg(null);
    setSearchOpen(false);
    setSelectedIds(new Set());
    setDeletingSelected(false);
    setProfileOpen(false);
    setLightbox(null);
    setContextMenu(null);
    setReplyTo(null);
    if (editingMsg) {
      setEditingMsg(null);
      setText(draft);
    }
  };

  const insertEmoji = (emoji: string) => {
    const el = textareaRef.current;
    const start = el?.selectionStart ?? text.length;
    const end = el?.selectionEnd ?? text.length;
    const next = text.slice(0, start) + emoji + text.slice(end);
    updateComposerText(next);
    window.requestAnimationFrame(() => {
      const target = textareaRef.current;
      if (!target) return;
      target.focus();
      const pos = start + emoji.length;
      target.setSelectionRange(pos, pos);
    });
  };

  const cycleSpeaker = () => {
    if (editingMsg) return;
    if (isDirect) {
      setAuthorKind((prev) => (prev === "user" ? "character" : "user"));
      return;
    }
    if (groupMembers.length === 0) {
      setAuthorKind("user");
      return;
    }
    if (authorKind === "user") {
      setAuthorKind("character");
      setSelectedGroupCharId(groupMembers[0].id);
      return;
    }
    const idx = groupMembers.findIndex((m) => m.id === selectedGroupCharId);
    if (idx === -1 || idx === groupMembers.length - 1) {
      setAuthorKind("user");
    } else {
      setSelectedGroupCharId(groupMembers[idx + 1].id);
    }
  };

  useEffect(() => {
    if (!contextMenu) return;
    const close = () => setContextMenu(null);
    window.addEventListener("click", close);
    window.addEventListener("scroll", close, true);
    return () => {
      window.removeEventListener("click", close);
      window.removeEventListener("scroll", close, true);
    };
  }, [contextMenu]);

  useEffect(() => {
    const onGlobalKeyDown = (e: KeyboardEvent) => {
      if (e.key === "Escape") {
        cancelComposerMode();
      }
    };
    window.addEventListener("keydown", onGlobalKeyDown);
    return () => window.removeEventListener("keydown", onGlobalKeyDown);
  });

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    await submitMessage();
  };

  const msgById = new Map(messages.map((m) => [m.id, m]));

  const scrollToMessage = (id: string) => {
    const el = msgRefs.current.get(id);
    el?.scrollIntoView({ behavior: "smooth", block: "center" });
    setHighlightedMsgId(id);
    if (highlightTimerRef.current !== null) {
      window.clearTimeout(highlightTimerRef.current);
    }
    highlightTimerRef.current = window.setTimeout(() => {
      setHighlightedMsgId(null);
    }, 1400);
  };

  const handleCopyMessage = (msg: Message) => {
    navigator.clipboard?.writeText(msg.content).catch(() => {});
    setCopiedMsgId(msg.id);
    if (copiedTimerRef.current !== null) {
      window.clearTimeout(copiedTimerRef.current);
    }
    copiedTimerRef.current = window.setTimeout(() => {
      setCopiedMsgId(null);
    }, 1200);
  };

  const renderMessageActions = (msg: Message) => (
    <div className="opacity-0 group-hover:opacity-100 transition-opacity flex items-center gap-0.5 mb-1">
      <button
        type="button"
        onClick={() => startReply(msg)}
        className="p-1 rounded-lg hover:bg-zinc-200 dark:hover:bg-zinc-800 text-zinc-500 cursor-pointer"
        title={t(lang, "reply")}
      >
        <Reply className="w-3.5 h-3.5" />
      </button>
      <button
        type="button"
        onClick={() => handleCopyMessage(msg)}
        className="p-1 rounded-lg hover:bg-zinc-200 dark:hover:bg-zinc-800 text-zinc-500 cursor-pointer"
        title={t(lang, copiedMsgId === msg.id ? "copied" : "copy")}
      >
        {copiedMsgId === msg.id ? (
          <Check className="w-3.5 h-3.5 text-emerald-500" />
        ) : (
          <Copy className="w-3.5 h-3.5" />
        )}
      </button>
      <button
        type="button"
        onClick={() => startEdit(msg)}
        className="p-1 rounded-lg hover:bg-zinc-200 dark:hover:bg-zinc-800 text-zinc-500 cursor-pointer"
        title={t(lang, "edit")}
      >
        <Pencil className="w-3.5 h-3.5" />
      </button>
      <button
        type="button"
        onClick={() => setDeletingMsg(msg)}
        className="p-1 rounded-lg hover:bg-rose-500/15 text-rose-500 cursor-pointer"
        title={t(lang, "delete")}
      >
        <Trash2 className="w-3.5 h-3.5" />
      </button>
    </div>
  );

  const isSameDay = (aMs: number, bMs: number) => {
    const a = new Date(aMs);
    const b = new Date(bMs);
    return (
      a.getFullYear() === b.getFullYear() &&
      a.getMonth() === b.getMonth() &&
      a.getDate() === b.getDate()
    );
  };

  const formatDatePill = (ms: number) => {
    const dt = new Date(ms);
    const now = new Date();
    const todayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    const yesterdayStart = new Date(todayStart);
    yesterdayStart.setDate(todayStart.getDate() - 1);
    const msgStart = new Date(dt.getFullYear(), dt.getMonth(), dt.getDate());
    if (msgStart.getTime() === todayStart.getTime()) return t(lang, "today");
    if (msgStart.getTime() === yesterdayStart.getTime()) return t(lang, "yesterday");
    return dt.toLocaleDateString(lang === "pt" ? "pt-BR" : "en-US", {
      day: "numeric",
      month: "short",
      ...(dt.getFullYear() !== now.getFullYear() ? { year: "numeric" } : {}),
    });
  };

  const toggleSelectMessage = (id: string) => {
    setSelectedIds((prev) => {
      const next = new Set(prev);
      if (next.has(id)) next.delete(id);
      else next.add(id);
      return next;
    });
  };

  const copySelectedMessages = () => {
    const joined = messages
      .filter((m) => selectedIds.has(m.id))
      .map((m) => m.content)
      .join("\n");
    navigator.clipboard?.writeText(joined).catch(() => {});
    setSelectedIds(new Set());
  };

  const formatTime = (ms: number) =>
    new Date(ms).toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" });

  const normalizedQuery = searchQuery.trim().toLowerCase();
  const searchMatches = normalizedQuery
    ? messages
        .filter((m) => m.content.toLowerCase().includes(normalizedQuery))
        .map((m) => m.id)
    : [];
  const safeSearchIdx =
    searchMatches.length === 0
      ? 0
      : Math.min(searchMatchIdx, searchMatches.length - 1);

  const stepSearch = (delta: number) => {
    if (searchMatches.length === 0) return;
    const nextIdx =
      (safeSearchIdx + delta + searchMatches.length) % searchMatches.length;
    setSearchMatchIdx(nextIdx);
    scrollToMessage(searchMatches[nextIdx]);
  };

  return (
    <div className="flex-1 flex flex-col h-full bg-white dark:bg-zinc-900/40">
      {/* Header */}
      {selectedIds.size > 0 ? (
        <header className="px-5 py-3.5 border-b border-zinc-200 dark:border-zinc-800/80 flex items-center justify-between bg-indigo-600/10 dark:bg-indigo-500/15 backdrop-blur-md">
          <div className="flex items-center gap-3">
            <SmoothButton
              variant="ghost"
              size="icon"
              onClick={() => setSelectedIds(new Set())}
            >
              <X className="w-4 h-4" />
            </SmoothButton>
            <span className="text-sm font-semibold text-zinc-900 dark:text-zinc-100">
              {selectedIds.size} {t(lang, "selectedCount")}
            </span>
          </div>
          <div className="flex items-center gap-1.5">
            <SmoothButton
              variant="ghost"
              size="sm"
              onClick={copySelectedMessages}
            >
              <Copy className="w-4 h-4" />
              {t(lang, "copy")}
            </SmoothButton>
            <SmoothButton
              variant="danger"
              size="sm"
              onClick={() => setDeletingSelected(true)}
            >
              <Trash2 className="w-4 h-4" />
              {t(lang, "delete")}
            </SmoothButton>
          </div>
        </header>
      ) : (
        <header className="px-5 py-3.5 border-b border-zinc-200 dark:border-zinc-800/80 flex items-center justify-between bg-white/80 dark:bg-zinc-950/70 backdrop-blur-md">
          <button
            type="button"
            onClick={() => setProfileOpen(true)}
            className="flex items-center gap-3 min-w-0 text-left hover:opacity-85 transition-opacity cursor-pointer"
          >
            <SmoothAvatar
              name={headerTitle}
              avatarPath={headerAvatar}
              color={headerColor}
            />
            <div className="min-w-0">
              <h2 className="font-semibold text-sm text-zinc-900 dark:text-zinc-100 truncate">
                {headerTitle}
              </h2>
              {headerSubtitle && (
                <p className="text-xs text-zinc-500 dark:text-zinc-400 truncate">
                  {headerSubtitle}
                </p>
              )}
            </div>
          </button>

          <div className="flex items-center gap-1">
            <SmoothButton
              variant="ghost"
              size="icon"
              title={t(lang, "searchInChat")}
              onClick={() => {
                setSearchOpen((v) => !v);
              }}
            >
              <Search className="w-4 h-4" />
            </SmoothButton>
            <SmoothButton variant="ghost" size="icon" onClick={onEditHeader}>
              <SlidersHorizontal className="w-4 h-4" />
            </SmoothButton>
          </div>
        </header>
      )}

      {searchOpen && (
        <div className="px-4 py-2 border-b border-zinc-200 dark:border-zinc-800/80 bg-zinc-50 dark:bg-zinc-950/90 flex items-center gap-2">
          <Search className="w-4 h-4 text-zinc-400 shrink-0" />
          <input
            type="text"
            autoFocus
            value={searchQuery}
            onChange={(e) => {
              const val = e.target.value;
              setSearchQuery(val);
              const q = val.trim().toLowerCase();
              const hits = q
                ? messages.filter((m) => m.content.toLowerCase().includes(q))
                : [];
              if (hits.length > 0) {
                const idx = hits.length - 1;
                setSearchMatchIdx(idx);
                scrollToMessage(hits[idx].id);
              } else {
                setSearchMatchIdx(0);
              }
            }}
            onKeyDown={(e) => {
              if (e.key === "Enter") {
                e.preventDefault();
                stepSearch(e.shiftKey ? -1 : 1);
              } else if (e.key === "Escape") {
                setSearchOpen(false);
              }
            }}
            placeholder={t(lang, "searchInChat")}
            className="flex-1 bg-transparent text-sm text-zinc-900 dark:text-zinc-100 placeholder:text-zinc-400 focus:outline-none"
          />
          <span className="text-xs text-zinc-500 shrink-0">
            {searchMatches.length > 0
              ? `${safeSearchIdx + 1}/${searchMatches.length}`
              : normalizedQuery
              ? t(lang, "noResults")
              : "0/0"}
          </span>
          <button
            type="button"
            disabled={searchMatches.length === 0}
            onClick={() => stepSearch(-1)}
            className="p-1 rounded hover:bg-zinc-200 dark:hover:bg-zinc-800 text-zinc-500 disabled:opacity-40 cursor-pointer"
          >
            <ChevronUp className="w-4 h-4" />
          </button>
          <button
            type="button"
            disabled={searchMatches.length === 0}
            onClick={() => stepSearch(1)}
            className="p-1 rounded hover:bg-zinc-200 dark:hover:bg-zinc-800 text-zinc-500 disabled:opacity-40 cursor-pointer"
          >
            <ChevronDown className="w-4 h-4" />
          </button>
          <button
            type="button"
            onClick={() => {
              setSearchOpen(false);
              setSearchQuery("");
            }}
            className="p-1 rounded hover:bg-zinc-200 dark:hover:bg-zinc-800 text-zinc-500 cursor-pointer"
          >
            <X className="w-4 h-4" />
          </button>
        </div>
      )}

      {(() => {
        const pinnedMessages = messages
          .filter((m) => m.pinned_at != null)
          .sort((a, b) => (b.pinned_at ?? 0) - (a.pinned_at ?? 0));
        if (pinnedMessages.length === 0) return null;
        const safePinnedIdx = pinnedIdx % pinnedMessages.length;
        const activePinned = pinnedMessages[safePinnedIdx];
        return (
          <div className="px-4 py-2 border-b border-zinc-200 dark:border-zinc-800/80 bg-indigo-50/80 dark:bg-indigo-950/30 flex items-center justify-between gap-2">
            <button
              type="button"
              onClick={() => {
                scrollToMessage(activePinned.id);
                if (pinnedMessages.length > 1) {
                  setPinnedIdx((i) => (i + 1) % pinnedMessages.length);
                }
              }}
              className="flex-1 min-w-0 flex items-center gap-2 text-left cursor-pointer hover:opacity-85 transition-opacity"
            >
              <Pin className="w-3.5 h-3.5 text-indigo-500 shrink-0" />
              <div className="min-w-0 flex-1">
                <span className="text-[11px] font-semibold text-indigo-600 dark:text-indigo-400 block">
                  {t(lang, "pinnedMessage")}
                  {pinnedMessages.length > 1
                    ? ` (${safePinnedIdx + 1}/${pinnedMessages.length})`
                    : ""}
                </span>
                <span className="text-xs text-zinc-700 dark:text-zinc-300 truncate block">
                  {activePinned.content}
                </span>
              </div>
            </button>
            <button
              type="button"
              title={t(lang, "unpinMessage")}
              onClick={() => onTogglePinMessage(activePinned.id, false)}
              className="p-1 rounded hover:bg-indigo-200/60 dark:hover:bg-indigo-900/50 text-zinc-500 cursor-pointer shrink-0"
            >
              <X className="w-3.5 h-3.5" />
            </button>
          </div>
        );
      })()}

      {/* Messages */}
      <div
        style={getWallpaperStyle(
          summary.conversation.wallpaper || globalWallpaper,
          isDark
        )}
        className="relative flex-1 min-h-0 flex flex-col"
      >
        <div
          ref={scrollContainerRef}
          onScroll={(e) => {
            const el = e.currentTarget;
            setShowScrollBottom(
              el.scrollHeight - el.scrollTop - el.clientHeight > 160
            );
          }}
          className="flex-1 overflow-y-auto px-5 py-4"
        >
        <AnimatePresence initial={false}>
          {messages.map((msg, index) => {
            const isUser = msg.author_kind === "user";
            const sameAuthorAs = (other?: Message) =>
              Boolean(
                other &&
                  other.author_kind === msg.author_kind &&
                  other.author_character_id === msg.author_character_id &&
                  other.author_name_snapshot === msg.author_name_snapshot &&
                  isSameDay(other.created_at, msg.created_at) &&
                  Math.abs(other.created_at - msg.created_at) <= 5 * 60 * 1000
              );
            const isFirstInGroup = !sameAuthorAs(messages[index - 1]);
            const isLastInGroup = !sameAuthorAs(messages[index + 1]);

            const authorChar = msg.author_character_id
              ? charMap.get(msg.author_character_id)
              : undefined;
            const authorName = isUser
              ? t(lang, "you")
              : authorChar?.name ??
                (msg.author_name_snapshot || t(lang, "removedCharacter"));
            const nameColor = authorChar?.bubble_color ?? "#A1A1AA";
            const quoted = msg.reply_to_message_id
              ? msgById.get(msg.reply_to_message_id)
              : undefined;
            const isShortInline =
              !quoted && msg.content.length <= 28 && !msg.content.includes("\n");

            const bubbleRadius = isUser
              ? isLastInGroup
                ? "rounded-2xl rounded-br-sm"
                : "rounded-2xl"
              : isLastInGroup
              ? "rounded-2xl rounded-bl-sm"
              : "rounded-2xl";

            const showDatePill =
              index === 0 || !isSameDay(messages[index - 1].created_at, msg.created_at);
            const swipeOffset = swipe?.id === msg.id ? swipe.offset : 0;

            return (
              <React.Fragment key={msg.id}>
                {showDatePill && (
                  <div className="flex justify-center my-3">
                    <span className="px-3 py-1 rounded-full text-[11px] font-medium bg-zinc-200/80 dark:bg-zinc-800/80 text-zinc-600 dark:text-zinc-300">
                      {formatDatePill(msg.created_at)}
                    </span>
                  </div>
                )}
                <motion.div
                  layout
                  initial={{ opacity: 0, y: 10, scale: 0.97 }}
                  animate={{ opacity: 1, y: 0, scale: 1 }}
                  exit={{ opacity: 0, scale: 0.92 }}
                  transition={springTransition}
                  onPointerDown={(e) => {
                    if (e.button !== 0 || selectedIds.size > 0) return;
                    const target = e.target as HTMLElement | null;
                    if (target?.closest("button, [role='button']")) return;
                    swipeStartRef.current = {
                      id: msg.id,
                      x: e.clientX,
                      y: e.clientY,
                      active: false,
                    };
                  }}
                  onPointerMove={(e) => {
                    const start = swipeStartRef.current;
                    if (!start || start.id !== msg.id) return;
                    const dx = e.clientX - start.x;
                    const dy = e.clientY - start.y;
                    if (!start.active) {
                      if (window.getSelection()?.toString()) {
                        swipeStartRef.current = null;
                        return;
                      }
                      if (Math.abs(dy) > 12 && Math.abs(dy) > dx) {
                        swipeStartRef.current = null;
                        return;
                      }
                      if (dx > 14 && dx > Math.abs(dy) * 1.5) {
                        start.active = true;
                        window.getSelection()?.removeAllRanges();
                      } else {
                        return;
                      }
                    }
                    setSwipe({
                      id: msg.id,
                      offset: Math.min(64, Math.max(0, dx)),
                    });
                  }}
                  onPointerUp={() => {
                    if (swipe?.id === msg.id && swipe.offset >= 42) {
                      startReply(msg);
                    }
                    swipeStartRef.current = null;
                    if (swipe?.id === msg.id) setSwipe(null);
                  }}
                  onPointerCancel={() => {
                    swipeStartRef.current = null;
                    if (swipe?.id === msg.id) setSwipe(null);
                  }}
                  onClick={() => {
                    if (selectedIds.size > 0) {
                      toggleSelectMessage(msg.id);
                    }
                  }}
                  className={cn(
                    "group relative flex flex-col w-full rounded-xl transition-colors",
                    isFirstInGroup ? (index === 0 ? "" : "mt-3.5") : "mt-1",
                    selectedIds.size > 0 && "cursor-pointer px-1",
                    selectedIds.has(msg.id) &&
                      "bg-indigo-500/15 ring-1 ring-indigo-500/40"
                  )}
                >
                  {swipeOffset > 2 && (
                    <div
                      style={{
                        opacity: Math.min(1, swipeOffset / 42),
                        transform: `translateY(-50%) scale(${0.6 + 0.4 * Math.min(1, swipeOffset / 42)})`,
                      }}
                      className="pointer-events-none absolute left-1 top-1/2 w-7 h-7 rounded-full bg-indigo-500/15 text-indigo-500 flex items-center justify-center"
                    >
                      <Reply className="w-3.5 h-3.5" />
                    </div>
                  )}
                  <div
                    style={{
                      transform:
                        swipeOffset > 0 ? `translateX(${swipeOffset}px)` : undefined,
                      transition:
                        swipe?.id === msg.id ? "none" : "transform 180ms ease-out",
                    }}
                    className={cn(
                      "flex flex-col max-w-[74%]",
                      isUser ? "ml-auto items-end" : "mr-auto items-start"
                    )}
                  >
                {!isDirect && !isUser && isFirstInGroup && (
                  <span
                    style={{ color: nameColor }}
                    className="text-[11px] font-semibold mb-1 pl-10"
                  >
                    {authorName}
                  </span>
                )}

                <div className="flex items-end gap-2">
                  {!isDirect && !isUser && (
                    isLastInGroup ? (
                      <button
                        type="button"
                        onClick={(e) => {
                          e.stopPropagation();
                          setLightbox({
                            name: authorName,
                            avatarPath: authorChar?.avatar_path,
                            color: nameColor,
                          });
                        }}
                        className="rounded-full cursor-pointer hover:opacity-85 transition-opacity shrink-0"
                      >
                        <SmoothAvatar
                          name={authorName}
                          avatarPath={authorChar?.avatar_path}
                          color={nameColor}
                          size="sm"
                        />
                      </button>
                    ) : (
                      <div className="w-8 shrink-0" />
                    )
                  )}

                  {isUser && renderMessageActions(msg)}

                  <div
                    ref={(el) => {
                      if (el) msgRefs.current.set(msg.id, el);
                      else msgRefs.current.delete(msg.id);
                    }}
                    onContextMenu={(e) => {
                      e.preventDefault();
                      setContextMenu({
                        x: Math.min(e.clientX, window.innerWidth - 210),
                        y: Math.min(e.clientY, window.innerHeight - 260),
                        msg,
                      });
                    }}
                    className={cn(
                      "px-3.5 py-2 text-sm leading-relaxed shadow-sm transition-shadow",
                      bubbleRadius,
                      isUser
                        ? "bg-indigo-600 text-white"
                        : "bg-zinc-200 text-zinc-900 dark:bg-zinc-800 dark:text-zinc-100",
                      highlightedMsgId === msg.id &&
                        "ring-2 ring-indigo-400 ring-offset-2 ring-offset-white dark:ring-offset-zinc-900"
                    )}
                  >
                    {quoted && (
                      <div
                        role="button"
                        tabIndex={0}
                        onClick={() => scrollToMessage(quoted.id)}
                        onKeyDown={(e) => {
                          if (e.key === "Enter" || e.key === " ") {
                            e.preventDefault();
                            scrollToMessage(quoted.id);
                          }
                        }}
                        className={cn(
                          "mb-1.5 pl-2.5 border-l-2 text-xs opacity-85 hover:opacity-100 truncate max-w-[260px] cursor-pointer transition-opacity",
                          isUser
                            ? "border-white/50"
                            : "border-indigo-500/60"
                        )}
                      >
                        <span className="font-semibold block">
                          {quoted.author_kind === "user"
                            ? t(lang, "you")
                            : quoted.author_name_snapshot}
                        </span>
                        {quoted.content}
                      </div>
                    )}

                    {isShortInline ? (
                      <div className="flex items-end gap-2">
                        <span className="whitespace-pre-wrap break-words">
                          {renderFormattedMessage(msg.content, (u) =>
                            api.openExternalUrl(u)
                          )}
                        </span>
                        <span className="text-[10px] opacity-70 shrink-0 leading-none pb-0.5 flex items-center gap-1">
                          {msg.pinned_at != null && <Pin className="w-2.5 h-2.5" />}
                          {msg.edited_at && <span>{t(lang, "edited")}</span>}
                          <span>{formatTime(msg.created_at)}</span>
                          {showTicks && isUser && (
                            <CheckCheck className="w-3 h-3 text-sky-200 shrink-0" />
                          )}
                        </span>
                      </div>
                    ) : (
                      <>
                        <p className="whitespace-pre-wrap break-words">
                          {renderFormattedMessage(msg.content, (u) =>
                            api.openExternalUrl(u)
                          )}
                        </p>
                        <div className="mt-1 flex items-center justify-end gap-1.5 text-[10px] opacity-70">
                          {msg.pinned_at != null && <Pin className="w-2.5 h-2.5" />}
                          {msg.edited_at && <span>{t(lang, "edited")}</span>}
                          <span>{formatTime(msg.created_at)}</span>
                          {showTicks && isUser && (
                            <CheckCheck className="w-3 h-3 text-sky-200 shrink-0" />
                          )}
                        </div>
                      </>
                    )}
                  </div>

                  {!isUser && renderMessageActions(msg)}
                </div>
                {msg.reactions && msg.reactions.length > 0 && (
                  <div
                    className={cn(
                      "flex flex-wrap gap-1 mt-1",
                      !isDirect && !isUser && "pl-10"
                    )}
                  >
                    {msg.reactions.map((emoji) => (
                      <button
                        key={emoji}
                        type="button"
                        onClick={() => onToggleReaction(msg.id, emoji)}
                        className="px-1.5 py-0.5 rounded-full text-xs bg-zinc-100 dark:bg-zinc-800/90 border border-zinc-200 dark:border-zinc-700/80 hover:border-indigo-500/50 transition-colors cursor-pointer"
                      >
                        {emoji}
                      </button>
                    ))}
                  </div>
                )}
                  </div>
              </motion.div>
              </React.Fragment>
            );
          })}
        </AnimatePresence>
        <div ref={bottomRef} />
        </div>
        {showScrollBottom && (
          <button
            type="button"
            onClick={() =>
              bottomRef.current?.scrollIntoView({ behavior: "smooth" })
            }
            aria-label="Scroll to bottom"
            className="absolute bottom-4 right-5 w-9 h-9 rounded-full bg-white dark:bg-zinc-800 border border-zinc-200 dark:border-zinc-700 shadow-md flex items-center justify-center text-zinc-600 dark:text-zinc-200 hover:bg-zinc-100 dark:hover:bg-zinc-700 transition-colors cursor-pointer"
          >
            <ArrowDown className="w-4 h-4" />
          </button>
        )}
      </div>

      {/* Composer */}
      <div className="relative p-3.5 border-t border-zinc-200 dark:border-zinc-800/80 bg-zinc-50/80 dark:bg-zinc-950/80 space-y-2.5">
        {emojiOpen && (
          <div className="absolute bottom-full right-3.5 mb-2 z-30 w-72 p-2.5 rounded-2xl border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900 shadow-xl grid grid-cols-8 gap-1">
            {QUICK_EMOJIS.map((emoji) => (
              <button
                key={emoji}
                type="button"
                onClick={() => insertEmoji(emoji)}
                className="h-8 rounded-lg hover:bg-zinc-100 dark:hover:bg-zinc-800 text-lg flex items-center justify-center cursor-pointer transition-colors"
              >
                {emoji}
              </button>
            ))}
          </div>
        )}
        {(replyTo || editingMsg) && (
          <div className="flex items-center justify-between px-3 py-1.5 rounded-xl bg-zinc-200/70 dark:bg-zinc-900 text-xs">
            <div className="truncate">
              <span className="font-semibold text-indigo-500 mr-1.5">
                {editingMsg ? t(lang, "editingMessage") : t(lang, "replyingTo")}:
              </span>
              <span className="text-zinc-600 dark:text-zinc-300">
                {(editingMsg ?? replyTo)?.content}
              </span>
            </div>
            <button
              type="button"
              onClick={cancelComposerMode}
              className="p-1 text-zinc-500 hover:text-zinc-200 cursor-pointer"
            >
              <X className="w-3.5 h-3.5" />
            </button>
          </div>
        )}

        <form onSubmit={handleSubmit} className="flex items-end gap-2">
          {!editingMsg && (() => {
            const activeChar = isDirect
              ? summary.character
              : groupMembers.find((m) => m.id === selectedGroupCharId);
            const activeName =
              authorKind === "user" ? t(lang, "you") : activeChar?.name ?? "?";
            const activeAvatar =
              authorKind === "user" ? null : activeChar?.avatar_path;
            const activeColor =
              authorKind === "user"
                ? "#4F46E5"
                : activeChar?.bubble_color ?? "#6366F1";

            return (
              <div className="relative shrink-0">
                <button
                  type="button"
                  title={`${t(lang, "speakingAs")}: ${activeName}`}
                  onClick={() => {
                    if (isDirect) {
                      cycleSpeaker();
                    } else {
                      setEmojiOpen(false);
                      setAuthorMenuOpen((v) => !v);
                    }
                  }}
                  className="h-10 px-2 rounded-xl border border-zinc-300 dark:border-zinc-800 bg-white dark:bg-zinc-900 hover:bg-zinc-100 dark:hover:bg-zinc-800 flex items-center gap-1.5 transition-colors cursor-pointer"
                >
                  <SmoothAvatar
                    name={activeName}
                    avatarPath={activeAvatar}
                    color={activeColor}
                    size="sm"
                  />
                  <span className="text-xs font-medium text-zinc-700 dark:text-zinc-200 max-w-[84px] truncate">
                    {activeName}
                  </span>
                  {isDirect ? (
                    <ArrowLeftRight className="w-3 h-3 text-zinc-400" />
                  ) : (
                    <ChevronDown className="w-3.5 h-3.5 text-zinc-400" />
                  )}
                </button>

                {!isDirect && authorMenuOpen && (
                  <div className="absolute bottom-full left-0 mb-2 z-30 min-w-[180px] p-1.5 rounded-xl border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900 shadow-xl space-y-0.5">
                    <button
                      type="button"
                      onClick={() => {
                        setAuthorKind("user");
                        setAuthorMenuOpen(false);
                      }}
                      className={cn(
                        "w-full flex items-center gap-2 px-2.5 py-1.5 rounded-lg text-xs text-left cursor-pointer transition-colors",
                        authorKind === "user"
                          ? "bg-indigo-600 text-white"
                          : "hover:bg-zinc-100 dark:hover:bg-zinc-800 text-zinc-800 dark:text-zinc-200"
                      )}
                    >
                      <SmoothAvatar name={t(lang, "you")} color="#4F46E5" size="sm" />
                      <span className="truncate font-medium">{t(lang, "you")}</span>
                    </button>
                    {groupMembers.map((member) => {
                      const active =
                        authorKind === "character" &&
                        selectedGroupCharId === member.id;
                      return (
                        <button
                          key={member.id}
                          type="button"
                          onClick={() => {
                            setAuthorKind("character");
                            setSelectedGroupCharId(member.id);
                            setAuthorMenuOpen(false);
                          }}
                          className={cn(
                            "w-full flex items-center gap-2 px-2.5 py-1.5 rounded-lg text-xs text-left cursor-pointer transition-colors",
                            active
                              ? "bg-indigo-600 text-white"
                              : "hover:bg-zinc-100 dark:hover:bg-zinc-800 text-zinc-800 dark:text-zinc-200"
                          )}
                        >
                          <SmoothAvatar
                            name={member.name}
                            avatarPath={member.avatar_path}
                            color={member.bubble_color}
                            size="sm"
                          />
                          <span className="truncate font-medium">{member.name}</span>
                        </button>
                      );
                    })}
                  </div>
                )}
              </div>
            );
          })()}

          <textarea
            ref={textareaRef}
            rows={1}
            value={text}
            onChange={(e) => updateComposerText(e.target.value)}
            onKeyDown={(e) => {
              if (e.key === "Enter" && !e.shiftKey) {
                e.preventDefault();
                submitMessage();
              } else if (e.key === "Escape") {
                e.preventDefault();
                cancelComposerMode();
              } else if (
                e.key === "ArrowUp" &&
                text === "" &&
                !editingMsg &&
                messages.length > 0
              ) {
                e.preventDefault();
                startEdit(messages[messages.length - 1]);
              } else if (
                e.key === "Tab" &&
                (text === "" || e.ctrlKey) &&
                !editingMsg
              ) {
                e.preventDefault();
                cycleSpeaker();
              }
            }}
            placeholder={t(lang, "typeMessage")}
            className="flex-1 px-4 py-2.5 text-sm rounded-xl bg-white dark:bg-zinc-900 border border-zinc-300 dark:border-zinc-800 focus:border-indigo-500 focus:outline-none text-zinc-900 dark:text-zinc-100 resize-none max-h-32 overflow-y-auto leading-snug"
          />
          <SmoothButton
            type="button"
            variant="ghost"
            size="icon"
            title={t(lang, "emoji")}
            onClick={() => setEmojiOpen((v) => !v)}
            className={cn(
              "w-10 h-10 shrink-0",
              emojiOpen && "bg-zinc-200/80 dark:bg-zinc-800"
            )}
          >
            <Smile className="w-4 h-4" />
          </SmoothButton>
          <SmoothButton type="submit" size="icon" className="w-10 h-10 shrink-0">
            {editingMsg ? <Check className="w-4 h-4" /> : <Send className="w-4 h-4" />}
          </SmoothButton>
        </form>
      </div>

      <SmoothModal
        open={deletingMsg !== null}
        onClose={() => setDeletingMsg(null)}
        title={t(lang, "deleteMessage")}
      >
        {deletingMsg && (
          <div className="space-y-4">
            <p className="text-sm text-zinc-600 dark:text-zinc-300">
              {t(lang, "confirmDeleteMessage")}
            </p>
            <div className="rounded-xl bg-zinc-100 dark:bg-zinc-800/70 px-3 py-2 text-xs text-zinc-600 dark:text-zinc-300 line-clamp-3 whitespace-pre-wrap">
              {deletingMsg.content}
            </div>
            <div className="flex justify-end gap-2">
              <SmoothButton
                type="button"
                variant="ghost"
                onClick={() => setDeletingMsg(null)}
              >
                {t(lang, "cancel")}
              </SmoothButton>
              <SmoothButton
                type="button"
                variant="danger"
                onClick={async () => {
                  const target = deletingMsg;
                  setDeletingMsg(null);
                  await onDeleteMessage(target.id);
                }}
              >
                <Trash2 className="w-4 h-4" />
                {t(lang, "delete")}
              </SmoothButton>
            </div>
          </div>
        )}
      </SmoothModal>

      <SmoothModal
        open={deletingSelected}
        onClose={() => setDeletingSelected(false)}
        title={t(lang, "deleteMessage")}
      >
        <div className="space-y-4">
          <p className="text-sm text-zinc-600 dark:text-zinc-300">
            {t(lang, "confirmDeleteSelected")} ({selectedIds.size})
          </p>
          <div className="flex justify-end gap-2">
            <SmoothButton
              type="button"
              variant="ghost"
              onClick={() => setDeletingSelected(false)}
            >
              {t(lang, "cancel")}
            </SmoothButton>
            <SmoothButton
              type="button"
              variant="danger"
              onClick={async () => {
                const ids = Array.from(selectedIds);
                setDeletingSelected(false);
                setSelectedIds(new Set());
                for (const id of ids) {
                  await onDeleteMessage(id);
                }
              }}
            >
              <Trash2 className="w-4 h-4" />
              {t(lang, "delete")}
            </SmoothButton>
          </div>
        </div>
      </SmoothModal>

      {contextMenu && (
        <div
          style={{ left: contextMenu.x, top: contextMenu.y }}
          onClick={(e) => e.stopPropagation()}
          className="fixed z-50 w-52 rounded-xl border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900 shadow-xl py-1 text-sm"
        >
          <div className="px-2 py-1.5 flex items-center justify-between border-b border-zinc-200 dark:border-zinc-800">
            {REACTION_EMOJIS.map((emoji) => {
              const active = contextMenu.msg.reactions?.includes(emoji);
              return (
                <button
                  key={emoji}
                  type="button"
                  onClick={() => {
                    const id = contextMenu.msg.id;
                    setContextMenu(null);
                    onToggleReaction(id, emoji);
                  }}
                  className={cn(
                    "w-7 h-7 rounded-lg text-base flex items-center justify-center transition-colors cursor-pointer",
                    active
                      ? "bg-indigo-500/20 ring-1 ring-indigo-500/50"
                      : "hover:bg-zinc-100 dark:hover:bg-zinc-800"
                  )}
                >
                  {emoji}
                </button>
              );
            })}
          </div>
          <button
            type="button"
            onClick={() => {
              const m = contextMenu.msg;
              setContextMenu(null);
              startReply(m);
            }}
            className="w-full flex items-center gap-2.5 px-3 py-2 text-left text-zinc-700 dark:text-zinc-200 hover:bg-zinc-100 dark:hover:bg-zinc-800 cursor-pointer"
          >
            <Reply className="w-4 h-4" />
            {t(lang, "reply")}
          </button>
          <button
            type="button"
            onClick={() => {
              const m = contextMenu.msg;
              setContextMenu(null);
              handleCopyMessage(m);
            }}
            className="w-full flex items-center gap-2.5 px-3 py-2 text-left text-zinc-700 dark:text-zinc-200 hover:bg-zinc-100 dark:hover:bg-zinc-800 cursor-pointer"
          >
            <Copy className="w-4 h-4" />
            {t(lang, "copy")}
          </button>
          <button
            type="button"
            onClick={() => {
              const m = contextMenu.msg;
              setContextMenu(null);
              startEdit(m);
            }}
            className="w-full flex items-center gap-2.5 px-3 py-2 text-left text-zinc-700 dark:text-zinc-200 hover:bg-zinc-100 dark:hover:bg-zinc-800 cursor-pointer"
          >
            <Pencil className="w-4 h-4" />
            {t(lang, "edit")}
          </button>
          <button
            type="button"
            onClick={() => {
              const m = contextMenu.msg;
              setContextMenu(null);
              onTogglePinMessage(m.id, m.pinned_at == null);
            }}
            className="w-full flex items-center gap-2.5 px-3 py-2 text-left text-zinc-700 dark:text-zinc-200 hover:bg-zinc-100 dark:hover:bg-zinc-800 cursor-pointer"
          >
            {contextMenu.msg.pinned_at != null ? (
              <PinOff className="w-4 h-4" />
            ) : (
              <Pin className="w-4 h-4" />
            )}
            {t(lang, contextMenu.msg.pinned_at != null ? "unpinMessage" : "pinMessage")}
          </button>
          <button
            type="button"
            onClick={() => {
              const m = contextMenu.msg;
              setContextMenu(null);
              toggleSelectMessage(m.id);
            }}
            className="w-full flex items-center gap-2.5 px-3 py-2 text-left text-zinc-700 dark:text-zinc-200 hover:bg-zinc-100 dark:hover:bg-zinc-800 cursor-pointer"
          >
            <CheckSquare className="w-4 h-4" />
            {t(lang, "selectMessages")}
          </button>
          <button
            type="button"
            onClick={() => {
              const m = contextMenu.msg;
              setContextMenu(null);
              setDeletingMsg(m);
            }}
            className="w-full flex items-center gap-2.5 px-3 py-2 text-left text-rose-500 hover:bg-rose-500/10 cursor-pointer"
          >
            <Trash2 className="w-4 h-4" />
            {t(lang, "delete")}
          </button>
        </div>
      )}

      <ProfileModal
        open={profileOpen}
        lang={lang}
        summary={summary}
        characters={characters}
        onClose={() => setProfileOpen(false)}
        onEdit={onEditHeader}
        onChangeWallpaper={onChangeWallpaper}
        onClearHistory={async () => {
          for (const m of messages) {
            await onDeleteMessage(m.id);
          }
        }}
        onOpenAvatar={(target) => setLightbox(target)}
      />

      <AvatarLightbox
        open={lightbox !== null}
        name={lightbox?.name ?? ""}
        avatarPath={lightbox?.avatarPath}
        color={lightbox?.color}
        onClose={() => setLightbox(null)}
      />
    </div>
  );
};
