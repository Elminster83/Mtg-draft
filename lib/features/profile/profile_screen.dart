import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/profile/user_profile.dart';
import '../../data/online/online_prefs.dart';
import 'player_avatar.dart';

/// Il mio profilo: soprannome, nome e foto. Si compila una volta e si usa in
/// ogni stanza.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.firstTime = false, this.picker});

  /// Mostra un messaggio di benvenuto: il profilo serve per giocare online.
  final bool firstTime;

  /// Per i test.
  final Future<String?> Function(ImageSource source)? picker;

  /// Restituisce il profilo salvato, chiedendolo se manca il soprannome.
  /// Null se l'utente torna indietro senza compilarlo.
  static Future<UserProfile?> ensure(BuildContext context) async {
    final current = await OnlinePrefs.instance?.loadProfile() ?? const UserProfile();
    if (current.isComplete) return current;
    if (!context.mounted) return null;
    return Navigator.of(context).push<UserProfile>(
      MaterialPageRoute(builder: (_) => const ProfileScreen(firstTime: true)),
    );
  }

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _nickname = TextEditingController();
  final _fullName = TextEditingController();
  final _archidekt = TextEditingController();
  String _avatar = '';
  bool _loaded = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await OnlinePrefs.instance?.loadProfile() ?? const UserProfile();
    if (!mounted) return;
    setState(() {
      _nickname.text = p.nickname;
      _fullName.text = p.fullName;
      _archidekt.text = p.archidektUser;
      _avatar = p.avatar;
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _nickname.dispose();
    _fullName.dispose();
    _archidekt.dispose();
    super.dispose();
  }

  /// Foto piccola (160 pixel) per non appesantire la stanza online.
  Future<String?> _pick(ImageSource source) async {
    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 160,
      maxHeight: 160,
      imageQuality: 70,
      preferredCameraDevice: CameraDevice.front,
    );
    if (file == null) return null;
    return base64Encode(await file.readAsBytes());
  }

  Future<void> _choosePhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Scegli dalla galleria'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera),
              title: const Text('Scatta una foto'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final avatar = await (widget.picker ?? _pick)(source);
      if (avatar != null && mounted) setState(() => _avatar = avatar);
    } catch (e) {
      if (mounted) setState(() => _error = 'Foto non caricata: $e');
    }
  }

  Future<void> _save() async {
    final nickname = _nickname.text.trim();
    if (nickname.isEmpty) {
      setState(() => _error = 'Scrivi il tuo soprannome: e\' il nome che vedono gli amici.');
      return;
    }
    final profile = UserProfile(
      nickname: nickname,
      fullName: _fullName.text.trim(),
      avatar: _avatar,
      archidektUser: _archidekt.text.trim(),
    );
    await OnlinePrefs.instance?.saveProfile(profile);
    if (mounted) Navigator.of(context).pop(profile);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Il mio profilo')),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (widget.firstTime)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(
                      'Prima di giocare con gli amici crea il tuo profilo. '
                      'Lo compili una volta sola: entrerai in ogni stanza con questo nome e questa foto.',
                      style: theme.textTheme.bodyLarge,
                    ),
                  ),
                Center(
                  child: GestureDetector(
                    onTap: _choosePhoto,
                    child: Stack(
                      children: [
                        ValueListenableBuilder(
                          valueListenable: _nickname,
                          builder: (_, v, _) => PlayerAvatar(name: v.text, avatar: _avatar, size: 120),
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: CircleAvatar(
                            radius: 18,
                            backgroundColor: theme.colorScheme.primary,
                            child: Icon(Icons.photo_camera, size: 20, color: theme.colorScheme.onPrimary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    TextButton(onPressed: _choosePhoto, child: const Text('Cambia foto')),
                    if (_avatar.isNotEmpty)
                      TextButton(
                        onPressed: () => setState(() => _avatar = ''),
                        child: const Text('Togli foto'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('nickname'),
                  controller: _nickname,
                  textCapitalization: TextCapitalization.words,
                  maxLength: UserProfile.maxNicknameLength,
                  decoration: const InputDecoration(
                    labelText: 'Soprannome (lo vedono gli amici)',
                    prefixIcon: Icon(Icons.badge),
                  ),
                ),
                TextField(
                  key: const Key('fullName'),
                  controller: _fullName,
                  textCapitalization: TextCapitalization.words,
                  maxLength: 40,
                  decoration: const InputDecoration(
                    labelText: 'Nome e cognome (facoltativo)',
                    prefixIcon: Icon(Icons.person),
                  ),
                ),
                TextField(
                  key: const Key('archidektUser'),
                  controller: _archidekt,
                  autocorrect: false,
                  maxLength: 40,
                  decoration: const InputDecoration(
                    labelText: 'Nome utente Archidekt (facoltativo)',
                    helperText: 'Per prendere i tuoi mazzi da archidekt.com in "I miei mazzi"',
                    prefixIcon: Icon(Icons.style),
                  ),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                  ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.check),
                  label: const Text('Salva profilo'),
                ),
              ],
            ),
    );
  }
}
