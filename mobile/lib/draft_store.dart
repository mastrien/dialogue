/// In-memory per-conversation message draft store so unsent text survives
/// navigating between conversations.
class DraftStore {
  static final Map<String, String> _drafts = {};

  static String get(String conversationId) => _drafts[conversationId] ?? '';

  static void set(String conversationId, String text) {
    if (text.trim().isEmpty) {
      _drafts.remove(conversationId);
    } else {
      _drafts[conversationId] = text;
    }
  }

  static void clearAll() => _drafts.clear();
}
