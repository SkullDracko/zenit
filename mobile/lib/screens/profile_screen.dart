import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../main.dart';
import 'home_screen.dart';
import 'admin_panel_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _api = ApiService();
  Map<String, dynamic>? _stats;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final stats = await _api.getStats();
    if (mounted) setState(() { _stats = stats; _loading = false; });
  }

  @override
  Widget build(BuildContext context) {
    final c = context;
    return Scaffold(
      appBar: AppBar(title: const Text('Perfil')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: Column(
              children: [
                Container(
                  width: 80,
                  height: 80,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: c.surface,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: c.primary.withOpacity(0.2),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(40),
                    child: Image.asset(
                      'assets/images/logo.png',
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text('Ciudadano',
                    style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: c.onSurface)),
                Text('Anónimo',
                    style: TextStyle(
                        fontSize: 14,
                        color: c.onSurface.withOpacity(0.5))),
              ],
            ),
          ),
          const SizedBox(height: 32),

          if (!_loading && _stats != null)
            Row(
              children: [
                _statCard(c, Icons.report_outlined,
                    '${_stats!['total_reports']}', 'REPORTES'),
                const SizedBox(width: 12),
                _statCard(c, Icons.thumb_up_outlined,
                    '${_stats!['total_votes']}', 'VOTOS'),
                const SizedBox(width: 12),
                _statCard(c, Icons.priority_high,
                    '${_stats!['urgent_reports']}', 'URGENTES'),
              ],
            ),
          const SizedBox(height: 32),

          Text('Configuración',
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: c.onSurface)),
          const SizedBox(height: 12),
          _settingTile(c, Icons.palette_outlined, 'Apariencia', (ctx) {
            showModalBottomSheet(
              context: ctx,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              builder: (sheetCtx) {
                final s = sheetCtx;
                return Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                          width: 36,
                          height: 4,
                          decoration: BoxDecoration(
                              color: s.onSurface.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(2))),
                      const SizedBox(height: 20),
                      Text('Apariencia',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: s.onSurface)),
                      const SizedBox(height: 20),
                      ListenableBuilder(
                        listenable: themeModeNotifier,
                        builder: (context, _) => Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ListTile(
                              leading: Icon(Icons.light_mode, color: s.primary),
                              title: Text('Claro',
                                  style: TextStyle(color: s.onSurface)),
                              trailing: Radio<ThemeMode>(
                                value: ThemeMode.light,
                                groupValue: themeModeNotifier.value,
                                onChanged: (_) {
                                  themeModeNotifier.value = ThemeMode.light;
                                  Navigator.pop(sheetCtx);
                                },
                                activeColor: s.primary,
                              ),
                              onTap: () {
                                themeModeNotifier.value = ThemeMode.light;
                                Navigator.pop(sheetCtx);
                              },
                            ),
                            ListTile(
                              leading: Icon(Icons.dark_mode, color: s.primary),
                              title: Text('Oscuro',
                                  style: TextStyle(color: s.onSurface)),
                              trailing: Radio<ThemeMode>(
                                value: ThemeMode.dark,
                                groupValue: themeModeNotifier.value,
                                onChanged: (_) {
                                  themeModeNotifier.value = ThemeMode.dark;
                                  Navigator.pop(sheetCtx);
                                },
                                activeColor: s.primary,
                              ),
                              onTap: () {
                                themeModeNotifier.value = ThemeMode.dark;
                                Navigator.pop(sheetCtx);
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          }),
          const SizedBox(height: 4),
          _settingTile(c, Icons.info_outline, 'Acerca de Zenit', (ctx) {
            showAboutDialog(
              context: ctx,
              applicationName: 'Zenit',
              applicationVersion: '2.0',
              applicationLegalese: 'Reportes ciudadanos. Mejorando tu ciudad.',
              children: [
                const Text(
                    'Zenit es una plataforma de reportes ciudadanos '
                    'que utiliza inteligencia artificial para clasificar '
                    'y priorizar fallas urbanas.',
                    style: TextStyle(height: 1.5)),
              ],
            );
          }),
          const SizedBox(height: 4),
          _settingTile(c, Icons.logout_outlined, 'Ir al inicio', (_) {
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const HomeScreen()),
              (route) => false,
            );
          }),
          const SizedBox(height: 4),
          _settingTile(c, Icons.model_training, 'Re-entrenar modelo', (_) async {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Iniciando re-entrenamiento...')),
            );
            final result = await _api.retrainModel();
            if (mounted) {
              final status = result?['status'] ?? 'error';
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Re-entrenamiento: $status')),
              );
            }
          }),
          const SizedBox(height: 4),
          _settingTile(c, Icons.admin_panel_settings, 'Panel de administración', (_) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AdminPanelScreen()),
            );
          }),
          const SizedBox(height: 4),
          _settingTile(c, Icons.dns_outlined, 'Configurar Servidor', (ctx) => _showServerDialog(ctx)),

          const SizedBox(height: 40),
          Center(
            child: Text('Zenit v2.0 • Hecho para tu ciudad',
                style: TextStyle(
                    fontSize: 12,
                    color: c.onSurface.withOpacity(0.35))),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  void _showServerDialog(BuildContext context) {
    final controller = TextEditingController(text: _api.baseUrl);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Configurar Servidor'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            hintText: 'http://10.100.x.x:8000',
            helperText: 'Incluye http:// y el puerto :8000',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('CANCELAR')),
          ElevatedButton(
            onPressed: () async {
              await _api.setBaseUrl(controller.text.trim());
              if (mounted) setState(() {});
              Navigator.pop(ctx);
              _load(); // Refresh stats
            },
            child: const Text('GUARDAR'),
          ),
        ],
      ),
    );
  }

  Widget _statCard(BuildContext c, IconData icon, String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
        decoration: BoxDecoration(
          color: c.primary.withOpacity(0.06),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(icon, size: 22, color: c.primary),
            const SizedBox(height: 6),
            Text(value,
                style: TextStyle(
                    color: c.onSurface,
                    fontSize: 22,
                    fontWeight: FontWeight.w800)),
            Text(label,
                style: TextStyle(
                    color: c.onSurface.withOpacity(0.5),
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.8)),
          ],
        ),
      ),
    );
  }

  Widget _settingTile(BuildContext c, IconData icon, String label, void Function(BuildContext) onTap) {
    return Card(
      child: ListTile(
        leading: Icon(icon, color: c.primary, size: 22),
        title: Text(label,
            style: TextStyle(
                fontWeight: FontWeight.w500, color: c.onSurface)),
        trailing: Icon(Icons.chevron_right,
            color: c.onSurface.withOpacity(0.3), size: 20),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onTap: () => onTap(context),
      ),
    );
  }
}
