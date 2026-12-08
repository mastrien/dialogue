import React, { useEffect, useState } from "react";
import { motion } from "motion/react";
import {
  Archive,
  ArchiveRestore,
  MessageSquare,
  Pin,
  PinOff,
  Plus,
  Search,
  Settings,
  Users,
  UserPlus,
} from "lucide-react";
import type { ConversationSummary, SearchMessageHit } from "@/types";
import { api } from "@/api";
import { t, type Language } from "@/i18n";
import { SmoothAvatar, SmoothButton, springTransition } from "./smoothui/Primitives";
import { cn } from "@/lib/utils";

interface SidebarProps {
  lang: Language;
  conversations: ConversationSummary[];
  selectedId: string | null;
  drafts?: Record<string, string>;
  onSelect: (id: string) => void;
  onSelectMessageHit: (conversationId: string, messageId: string) => void;
  onTogglePin: (id: string, pinned: boolean) => Promise<void> | void;
  onToggleArchive: (id: string, archived: boolean) => Promise<void> | void;
  onNewCharacter: () => void;
  onNewGroup: () => void;
  onOpenSettings: () => void;
}

export const Sidebar: React.FC<SidebarProps> = ({
  lang,
  conversations,
  selectedId,
  drafts,
  onSelect,
  onSelectMessageHit,
  onTogglePin,
  onToggleArchive,
  onNewCharacter,
  onNewGroup,
  onOpenSettings,
}) => {
  const [query, setQuery] = useState("");
  const [filter, setFilter] = useState<"all" | "direct" | "group" | "archived">("all");
  const [messageHits, setMessageHits] = useState<SearchMessageHit[]>([]);
  const [contextMenu, setContextMenu] = useState<{
    item: ConversationSummary;
    x: number;
    y: number;
  } | null>(null);

  useEffect(() => {
    const trimmed = query.trim();
    if (!trimmed) {
      setMessageHits([]);
      return;
    }
    let cancelled = false;
    const timer = window.setTimeout(async () => {
      try {
        const hits = await api.searchMessages(trimmed);
        if (!cancelled) setMessageHits(hits);
      } catch {
        if (!cancelled) setMessageHits([]);
      }
    }, 150);
    return () => {
      cancelled = true;
      window.clearTimeout(timer);
    };
  }, [query]);

  useEffect(() => {
    if (!contextMenu) return;
    const close = () => setContextMenu(null);
    const onKey = (e: KeyboardEvent) => {
      if (e.key === "Escape") setContextMenu(null);
    };
    window.addEventListener("click", close);
    window.addEventListener("keydown", onKey);
    return () => {
      window.removeEventListener("click", close);
      window.removeEventListener("keydown", onKey);
    };
  }, [contextMenu]);

  const archivedCount = conversations.filter(
    (item) => item.conversation.archived_at != null
  ).length;

  const filtered = conversations.filter((item) => {
    const isArchived = item.conversation.archived_at != null;
    if (filter === "archived") {
      if (!isArchived) return false;
    } else {
      if (isArchived) return false;
      if (filter !== "all" && item.conversation.kind !== filter) {
        return false;
      }
    }
    const title =
      item.conversation.kind === "direct"
        ? item.character?.name ?? ""
        : item.conversation.name;
    return title.toLowerCase().includes(query.toLowerCase());
  });

  const formatSmartListDate = (ms?: number) => {
    if (!ms) return "";
    const dt = new Date(ms);
    const now = new Date();
    const startOfToday = new Date(now.getFullYear(), now.getMonth(), now.getDate());
    const startOfYesterday = new Date(startOfToday);
    startOfYesterday.setDate(startOfToday.getDate() - 1);
    const startOfMsg = new Date(dt.getFullYear(), dt.getMonth(), dt.getDate());

    if (startOfMsg.getTime() === startOfToday.getTime()) {
      return dt.toLocaleTimeString([], { hour: "2-digit", minute: "2-digit" });
    }
    if (startOfMsg.getTime() === startOfYesterday.getTime()) {
      return t(lang, "yesterday");
    }
    return dt.toLocaleDateString(lang === "pt" ? "pt-BR" : "en-US", {
      day: "2-digit",
      month: "2-digit",
      ...(dt.getFullYear() !== now.getFullYear() ? { year: "2-digit" } : {}),
    });
  };

  return (
    <aside className="w-80 shrink-0 border-r border-zinc-200 dark:border-zinc-800/80 bg-zinc-50/70 dark:bg-zinc-950 flex flex-col h-full">
      <div className="p-4 flex items-center justify-between border-b border-zinc-200 dark:border-zinc-800/80">
        <h1 className="text-lg font-bold tracking-tight text-zinc-900 dark:text-zinc-100">
          {t(lang, "appTitle")}
        </h1>
        <div className="flex items-center gap-1">
          <SmoothButton
            variant="ghost"
            size="icon"
            title={t(lang, "newCharacter")}
            onClick={onNewCharacter}
          >
            <UserPlus className="w-4 h-4" />
          </SmoothButton>
          <SmoothButton
            variant="ghost"
            size="icon"
            title={t(lang, "newGroup")}
            onClick={onNewGroup}
          >
            <Users className="w-4 h-4" />
          </SmoothButton>
          <SmoothButton
            variant="ghost"
            size="icon"
            title={t(lang, "settings")}
            onClick={onOpenSettings}
          >
            <Settings className="w-4 h-4" />
          </SmoothButton>
        </div>
      </div>

      <div className="px-3 pt-3 pb-2 space-y-2">
        <div className="relative">
          <Search className="w-4 h-4 absolute left-3 top-1/2 -translate-y-1/2 text-zinc-400" />
          <input
            type="text"
            value={query}
            onChange={(e) => setQuery(e.target.value)}
            placeholder={t(lang, "searchPlaceholder")}
            className="w-full pl-9 pr-3 py-2 text-sm rounded-xl bg-zinc-200/70 dark:bg-zinc-900 border border-transparent focus:border-indigo-500/50 focus:outline-none text-zinc-900 dark:text-zinc-100 placeholder:text-zinc-500 transition-colors"
          />
        </div>
        <div className="flex flex-wrap items-center gap-1.5">
          {(
            [
              ["all", t(lang, "filterAll")],
              ["direct", t(lang, "filterDirect")],
              ["group", t(lang, "filterGroups")],
              ...(archivedCount > 0 || filter === "archived"
                ? ([
                    [
                      "archived",
                      archivedCount > 0
                        ? `${t(lang, "archived")} (${archivedCount})`
                        : t(lang, "archived"),
                    ],
                  ] as const)
                : []),
            ] as const
          ).map(([key, label]) => (
            <button
              key={key}
              type="button"
              onClick={() => setFilter(key)}
              className={cn(
                "px-2.5 py-1 rounded-lg text-xs font-medium transition-colors cursor-pointer",
                filter === key
                  ? "bg-indigo-600 text-white"
                  : "bg-zinc-200/70 dark:bg-zinc-900 text-zinc-600 dark:text-zinc-400 hover:text-zinc-900 dark:hover:text-zinc-200"
              )}
            >
              {label}
            </button>
          ))}
        </div>
      </div>

      <div className="flex-1 overflow-y-auto px-2 pb-4 space-y-1">
        {filtered.length === 0 && messageHits.length === 0 ? (
          <div className="px-4 py-8 text-center text-xs text-zinc-500 space-y-3">
            <p>{query.trim() ? t(lang, "noResults") : t(lang, "noConversations")}</p>
            {!query.trim() && (
              <SmoothButton variant="outline" size="sm" onClick={onNewCharacter}>
                <Plus className="w-3.5 h-3.5" />
                {t(lang, "newCharacter")}
              </SmoothButton>
            )}
          </div>
        ) : (
          <>
            {filtered.map((item) => {
            const isDirect = item.conversation.kind === "direct";
            const title = isDirect
              ? item.character?.name ?? "?"
              : item.conversation.name;
            const avatar = isDirect
              ? item.character?.avatar_path
              : item.conversation.avatar_path;
            const color = isDirect
              ? item.character?.bubble_color ?? "#6366F1"
              : "#10B981";
            const isSelected = item.conversation.id === selectedId;

            return (
              <motion.button
                key={item.conversation.id}
                layout
                transition={springTransition}
                onClick={() => onSelect(item.conversation.id)}
                onContextMenu={(e) => {
                  e.preventDefault();
                  e.stopPropagation();
                  const x = Math.min(e.clientX, window.innerWidth - 190);
                  const y = Math.min(e.clientY, window.innerHeight - 110);
                  setContextMenu({ item, x, y });
                }}
                className={cn(
                  "w-full flex items-center gap-3 p-2.5 rounded-xl text-left transition-colors cursor-pointer",
                  isSelected
                    ? "bg-indigo-600/15 dark:bg-indigo-500/15 ring-1 ring-indigo-500/30"
                    : "hover:bg-zinc-200/60 dark:hover:bg-zinc-900"
                )}
              >
                <SmoothAvatar name={title} avatarPath={avatar} color={color} />
                <div className="flex-1 min-w-0">
                  <div className="flex items-center justify-between gap-2">
                    <span className="font-medium text-sm text-zinc-900 dark:text-zinc-100 truncate">
                      {title}
                    </span>
                    <span className="inline-flex items-center gap-1 text-[11px] text-zinc-500 shrink-0">
                      {item.conversation.pinned_at != null && (
                        <Pin className="w-3 h-3 text-indigo-500" />
                      )}
                      {formatSmartListDate(item.last_message?.created_at)}
                    </span>
                  </div>
                  <p className="text-xs text-zinc-500 dark:text-zinc-400 truncate mt-0.5">
                    {(() => {
                      const draftText = drafts?.[item.conversation.id]?.trim();
                      if (draftText) {
                        return (
                          <>
                            <span className="text-rose-500 dark:text-rose-400 font-medium">
                              {t(lang, "draft")}:{" "}
                            </span>
                            {draftText}
                          </>
                        );
                      }
                      const last = item.last_message;
                      if (!last) return t(lang, "noMessagesYet");
                      const prefix =
                        last.author_kind === "user"
                          ? t(lang, "you")
                          : last.author_name_snapshot || item.character?.name || "";
                      return prefix ? `${prefix}: ${last.content}` : last.content;
                    })()}
                  </p>
                </div>
              </motion.button>
            );
          })}
          {query.trim().length > 0 && messageHits.length > 0 && (
            <div className="pt-2 space-y-1">
              <div className="px-2.5 py-1 flex items-center gap-1.5 text-[11px] font-semibold uppercase tracking-wider text-zinc-500">
                <MessageSquare className="w-3 h-3" />
                {t(lang, "messagesSection")}
              </div>
              {messageHits.map((hit) => {
                const author =
                  hit.message.author_kind === "user"
                    ? t(lang, "you")
                    : hit.message.author_name_snapshot;
                return (
                  <button
                    key={hit.message.id}
                    type="button"
                    onClick={() =>
                      onSelectMessageHit(hit.conversation_id, hit.message.id)
                    }
                    className="w-full p-2.5 rounded-xl text-left hover:bg-zinc-200/60 dark:hover:bg-zinc-900 transition-colors cursor-pointer"
                  >
                    <div className="flex items-center justify-between gap-2">
                      <span className="font-medium text-xs text-zinc-900 dark:text-zinc-100 truncate">
                        {hit.conversation_title}
                      </span>
                      <span className="text-[11px] text-zinc-500 shrink-0">
                        {formatSmartListDate(hit.message.created_at)}
                      </span>
                    </div>
                    <p className="text-xs text-zinc-500 dark:text-zinc-400 truncate mt-0.5">
                      {author ? `${author}: ${hit.message.content}` : hit.message.content}
                    </p>
                  </button>
                );
              })}
            </div>
          )}
          </>
        )}
      </div>

      {contextMenu && (
        <div
          style={{ left: contextMenu.x, top: contextMenu.y }}
          onClick={(e) => e.stopPropagation()}
          className="fixed z-50 w-44 rounded-xl border border-zinc-200 dark:border-zinc-800 bg-white dark:bg-zinc-900 shadow-xl py-1 text-xs"
        >
          {(() => {
            const isPinned = contextMenu.item.conversation.pinned_at != null;
            const isArchived = contextMenu.item.conversation.archived_at != null;
            return (
              <>
                <button
                  type="button"
                  onClick={() => {
                    onTogglePin(contextMenu.item.conversation.id, !isPinned);
                    setContextMenu(null);
                  }}
                  className="w-full px-3 py-2 flex items-center gap-2 hover:bg-zinc-100 dark:hover:bg-zinc-800 text-zinc-800 dark:text-zinc-200 cursor-pointer"
                >
                  {isPinned ? (
                    <PinOff className="w-3.5 h-3.5" />
                  ) : (
                    <Pin className="w-3.5 h-3.5" />
                  )}
                  {t(lang, isPinned ? "unpin" : "pin")}
                </button>
                <button
                  type="button"
                  onClick={() => {
                    onToggleArchive(contextMenu.item.conversation.id, !isArchived);
                    setContextMenu(null);
                  }}
                  className="w-full px-3 py-2 flex items-center gap-2 hover:bg-zinc-100 dark:hover:bg-zinc-800 text-zinc-800 dark:text-zinc-200 cursor-pointer"
                >
                  {isArchived ? (
                    <ArchiveRestore className="w-3.5 h-3.5" />
                  ) : (
                    <Archive className="w-3.5 h-3.5" />
                  )}
                  {t(lang, isArchived ? "unarchive" : "archive")}
                </button>
              </>
            );
          })()}
        </div>
      )}
    </aside>
  );
};
