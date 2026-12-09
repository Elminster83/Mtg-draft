import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'update_checker.dart';

/// Riga "Verifica aggiornamenti": mostra la versione installata e, al tocco,
/// controlla subito su GitHub se ce n'e' una nuova.
class UpdateTile extends StatefulWidget {
  const UpdateTile({super.key});

  @override
  State<UpdateTile> createState() => _UpdateTileState();
}

class _UpdateTileState extends State<UpdateTile> {
  String _version = '';
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (mounted) setState(() => _version = info.version);
    }).catchError((_) {});
  }

  Future<void> _check() async {
    setState(() => _checking = true);
    await UpdateChecker.checkManually(context);
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.system_update),
        title: const Text('Verifica aggiornamenti'),
        subtitle: Text(_version.isEmpty ? 'Versione installata' : 'Versione installata: $_version'),
        trailing: _checking
            ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.chevron_right),
        onTap: _checking ? null : _check,
      ),
    );
  }
}
