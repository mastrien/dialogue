import React, { useState } from "react";
import { motion } from "motion/react";
import { Plus, Search, Settings, Users, UserPlus } from "lucide-react";
import type { ConversationSummary } from "@/types";
import { t, type Language } from "@/i18n";
import { SmoothAvatar, SmoothButton, springTransition } from "./smoothui/Primitives";
import { cn } from "@/lib/utils";

interface SidebarProps {
  lang: Language;
  conversations: ConversationSummary[];
  selectedId: string | null;
  drafts?: Record<string, string>;
  onSelect: (id: string) => void;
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
  onNewCharacter,
  onNewGroup,
  onOpenSettings,
}) => {
  const [query, setQuery] = useState("");
  const [filter, setFilter] = useState<"all" | "direct" | "group">("all");

  const filtered = conversations.filter((item) => {
    if (filter !== "all" && item.conversation.kind !== filter) {
      return false;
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
        <div className="flex items-center gap-1.5">
          {(
            [
              ["all", t(lang, "filterAll")],
              ["direct", t(lang, "filterDirect")],
              ["group", t(lang, "filterGroups")],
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
        {filtered.length === 0 ? (
          <div className="px-4 py-8 text-center text-xs text-zinc-500 space-y-3">
            <p>{t(lang, "noConversations")}</p>
            <SmoothButton variant="outline" size="sm" onClick={onNewCharacter}>
              <Plus className="w-3.5 h-3.5" />
              {t(lang, "newCharacter")}
            </SmoothButton>
          </div>
        ) : (
          filtered.map((item) => {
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
                    <span className="text-[11px] text-zinc-500 shrink-0">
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
          })
        )}
      </div>
    </aside>
  );
};
