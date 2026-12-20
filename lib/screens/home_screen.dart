import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../app_name.dart';
import '../app_theme.dart';
import '../services/auth_service.dart';
import '../services/chat_service.dart';
import '../widgets/photo_image.dart'
    if (dart.library.js_interop) '../widgets/photo_image_web.dart';
import 'login_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.auth});

  final AuthService auth;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final ChatService _chat = ChatService(widget.auth);
  final _search = TextEditingController();
  String? _selected;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _chat.start();
  }

  @override
  void dispose() {
    _search.dispose();
    _chat.dispose();
    super.dispose();
  }

  Future<void> _logout() async {
    final server = widget.auth.wsUrl;
    await widget.auth.logout();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => LoginScreen(serverUrl: server)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 760;
        return PopScope(
          canPop: wide || _selected == null,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _select(null);
          },
          child: Scaffold(
            body: SafeArea(
              child: ListenableBuilder(
                listenable: _chat,
                builder: (context, _) {
                  final contacts = _contacts();
                  final selected = _selected;
                  final conversation = selected == null
                      ? const _EmptyState(
                          icon: Icons.forum_outlined,
                          title: 'Tes conversations',
                          message: 'Sélectionne un contact pour discuter.',
                        )
                      : _Conversation(
                          key: ValueKey(selected),
                          chat: _chat,
                          peer: selected,
                          onBack: wide ? null : () => _select(null),
                        );
                  if (!wide) return selected == null ? contacts : conversation;
                  return Row(
                    children: [
                      SizedBox(width: 320, child: contacts),
                      const VerticalDivider(width: 1, color: AppColors.border),
                      Expanded(child: conversation),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  void _select(String? contact) {
    _chat.viewContact(contact);
    setState(() => _selected = contact);
  }

  Widget _contacts() {
    final all = _chat.contacts;
    final contacts = all
        .where((name) => name.toLowerCase().contains(_query))
        .toList();
    final onlineCount = all.where(_chat.isOnline).length;
    return ColoredBox(
      color: AppColors.sidebar,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 19, 13, 13),
            child: Row(
              children: [
                Container(
                  width: 39,
                  height: 39,
                  decoration: BoxDecoration(
                    color: AppColors.mint,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.forum_rounded,
                    size: 21,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 11),
                const Expanded(
                  child: FittedBox(
                    alignment: Alignment.centerLeft,
                    fit: BoxFit.scaleDown,
                    child: Text(
                      appName,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _logout,
                  tooltip: 'Se déconnecter',
                  icon: const Icon(Icons.logout, color: AppColors.sidebarMuted),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 2, 18, 16),
            child: Row(
              children: [
                _Avatar(name: _chat.username, online: _chat.connected),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _chat.username,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        _chat.status,
                        style: const TextStyle(
                          color: AppColors.sidebarMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_chat.connecting)
            const LinearProgressIndicator(
              minHeight: 2,
              color: AppColors.mint,
              backgroundColor: AppColors.sidebarSelected,
            )
          else
            const Divider(height: 1, color: AppColors.sidebarSelected),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 17, 18, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Discussions',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      '$onlineCount en ligne',
                      style: const TextStyle(
                        color: AppColors.sidebarMuted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _search,
                  onChanged: (value) =>
                      setState(() => _query = value.trim().toLowerCase()),
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  cursorColor: AppColors.mint,
                  decoration: InputDecoration(
                    hintText: 'Rechercher un contact',
                    hintStyle: const TextStyle(color: AppColors.sidebarMuted),
                    prefixIcon: const Icon(
                      Icons.search,
                      color: AppColors.sidebarMuted,
                    ),
                    fillColor: AppColors.sidebarSelected,
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(13),
                      borderSide: BorderSide.none,
                    ),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: contacts.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      _query.isNotEmpty
                          ? 'Aucun contact trouvé.'
                          : (_chat.connected
                                ? 'Connecte un autre compte au même serveur pour commencer.'
                                : _chat.status),
                      style: const TextStyle(color: AppColors.sidebarMuted),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                    itemCount: contacts.length,
                    itemBuilder: (context, index) {
                      final name = contacts[index];
                      final history = _chat.history(name);
                      final latest = history.isEmpty
                          ? null
                          : history.last.message;
                      final online = _chat.isOnline(name);
                      final unread = _chat.unreadCount(name);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                          selected: _selected == name,
                          selectedTileColor: AppColors.sidebarSelected,
                          selectedColor: Colors.white,
                          textColor: Colors.white,
                          leading: _Avatar(name: name, online: online),
                          title: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: unread > 0
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            latest?.text ??
                                (latest != null
                                    ? 'Photo'
                                    : (online ? 'En ligne' : 'Hors ligne')),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.sidebarMuted,
                            ),
                          ),
                          trailing: unread == 0
                              ? null
                              : Badge(
                                  backgroundColor: AppColors.mint,
                                  textColor: AppColors.primary,
                                  label: Text(unread > 99 ? '99+' : '$unread'),
                                ),
                          onTap: () => _select(name),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _Conversation extends StatefulWidget {
  const _Conversation({
    super.key,
    required this.chat,
    required this.peer,
    this.onBack,
  });

  final ChatService chat;
  final String peer;
  final VoidCallback? onBack;

  @override
  State<_Conversation> createState() => _ConversationState();
}

class _ConversationState extends State<_Conversation> {
  final _text = TextEditingController();
  bool _busy = false;
  Uint8List? _attachment;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _notify(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickPhoto() async {
    setState(() => _busy = true);
    try {
      const images = XTypeGroup(
        label: 'Photos',
        extensions: ['jpg', 'jpeg', 'png', 'webp', 'gif'],
        mimeTypes: ['image/jpeg', 'image/png', 'image/webp', 'image/gif'],
        uniformTypeIdentifiers: [
          'public.jpeg',
          'public.png',
          'org.webmproject.webp',
          'com.compuserve.gif',
        ],
      );
      final file = await openFile(acceptedTypeGroups: [images]);
      if (!mounted || file == null) return;
      final length = await file.length();
      if (!mounted) return;
      if (length == 0 || length > maxPhotoBytes) {
        _notify('Choisis une photo de 5 Mo maximum.');
        return;
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.isEmpty || bytes.length > maxPhotoBytes) {
        _notify('Cette photo est vide ou dépasse 5 Mo.');
        return;
      }
      setState(() => _attachment = bytes);
    } catch (_) {
      if (mounted) _notify('Impossible d’ouvrir la photo.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final photo = _attachment;
    final text = _text.text.trim();
    if (_busy ||
        !widget.chat.isOnline(widget.peer) ||
        (photo == null && text.isEmpty)) {
      return;
    }

    setState(() => _busy = true);
    final sent = await widget.chat.send(
      widget.peer,
      photo == null ? ChatMessage.text(text) : ChatMessage.photo(photo),
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (sent && photo != null) _attachment = null;
      if (sent && photo == null) _text.clear();
    });
    if (!sent) {
      _notify('Envoi non confirmé. Vérifie que le contact est en ligne.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final online = widget.chat.isOnline(widget.peer);
    final history = widget.chat.history(widget.peer);
    final attachment = _attachment;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ColoredBox(
          color: AppColors.surface,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                if (widget.onBack != null) BackButton(onPressed: widget.onBack),
                _Avatar(name: widget.peer, online: online),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.peer,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        widget.chat.connected
                            ? (online ? 'En ligne' : 'Hors ligne')
                            : widget.chat.status,
                        style: TextStyle(
                          color: online ? AppColors.primary : AppColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1, color: AppColors.border),
        if (widget.chat.receiveError case final error?)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(error, textAlign: TextAlign.center),
          ),
        Expanded(
          child: history.isEmpty
              ? _EmptyState(
                  icon: Icons.chat_bubble_outline,
                  title: 'Aucun message',
                  message: online
                      ? 'Envoie un premier message ou une photo.'
                      : 'Ce contact est hors ligne.',
                )
              : ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 16,
                  ),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: history.length,
                  itemBuilder: (context, i) =>
                      _MessageBubble(entry: history[history.length - 1 - i]),
                ),
        ),
        const Divider(height: 1, color: AppColors.border),
        ColoredBox(
          color: AppColors.surface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (attachment != null)
                ListTile(
                  leading: SizedBox(
                    width: 48,
                    height: 48,
                    child: PhotoImage(bytes: attachment),
                  ),
                  title: const Text('Photo à envoyer'),
                  trailing: IconButton(
                    tooltip: 'Retirer la photo',
                    onPressed: _busy
                        ? null
                        : () => setState(() => _attachment = null),
                    icon: const Icon(Icons.close),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Joindre une photo',
                      onPressed: online && !_busy ? _pickPhoto : null,
                      icon: const Icon(Icons.image_outlined),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _text,
                        enabled: online && !_busy && attachment == null,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: maxTextCharacters,
                        textInputAction: TextInputAction.send,
                        onSubmitted: online ? (_) => _send() : null,
                        decoration: InputDecoration(
                          hintText: attachment != null
                              ? 'Photo sélectionnée'
                              : (online
                                    ? 'Écris un message…'
                                    : 'Contact hors ligne'),
                          counterText: '',
                          isDense: true,
                          filled: true,
                          fillColor: AppColors.background,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ListenableBuilder(
                      listenable: _text,
                      builder: (context, _) => IconButton.filled(
                        tooltip: 'Envoyer',
                        onPressed:
                            online &&
                                !_busy &&
                                (attachment != null ||
                                    _text.text.trim().isNotEmpty)
                            ? _send
                            : null,
                        icon: const Icon(Icons.send_rounded),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.entry});

  final ChatEntry entry;

  @override
  Widget build(BuildContext context) {
    final photo = entry.message.photo;
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(entry.time),
      alwaysUse24HourFormat: true,
    );
    return FractionallySizedBox(
      alignment: entry.mine ? Alignment.centerRight : Alignment.centerLeft,
      widthFactor: 0.84,
      child: Align(
        alignment: entry.mine ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 7),
          constraints: const BoxConstraints(maxWidth: 480),
          decoration: BoxDecoration(
            color: entry.mine ? AppColors.mint : AppColors.surface,
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(16),
              topRight: const Radius.circular(16),
              bottomLeft: Radius.circular(entry.mine ? 16 : 4),
              bottomRight: Radius.circular(entry.mine ? 4 : 16),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (photo == null)
                SelectableText(entry.message.text!)
              else
                Semantics(
                  button: true,
                  label: 'Agrandir la photo',
                  child: InkWell(
                    onTap: () => showDialog<void>(
                      context: context,
                      builder: (context) => Dialog(
                        child: Stack(
                          alignment: Alignment.topRight,
                          children: [
                            InteractiveViewer(
                              minScale: 1,
                              maxScale: 5,
                              child: SizedBox(
                                width: 720,
                                height: MediaQuery.sizeOf(context).height * 0.7,
                                child: PhotoImage(
                                  bytes: photo,
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                            IconButton.filledTonal(
                              tooltip: 'Fermer la photo',
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.close),
                            ),
                          ],
                        ),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: 260,
                        height: 180,
                        child: PhotoImage(bytes: photo, fit: BoxFit.contain),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 4),
              Text(
                time,
                style: const TextStyle(color: AppColors.muted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.online});

  final String name;
  final bool online;

  @override
  Widget build(BuildContext context) => Badge(
    backgroundColor: online ? AppColors.online : AppColors.sidebarMuted,
    smallSize: 9,
    alignment: Alignment.bottomRight,
    child: CircleAvatar(
      backgroundColor: AppColors.mint,
      foregroundColor: AppColors.primary,
      child: Text(name.characters.first.toUpperCase()),
    ),
  );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 40, color: AppColors.primary),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted),
          ),
        ],
      ),
    ),
  );
}
