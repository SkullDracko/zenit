import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../main.dart';

class AdminPanelScreen extends StatefulWidget {
  const AdminPanelScreen({super.key});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  final _api = ApiService();
  List<dynamic> _pendingReports = [];
  Map<String, dynamic>? _stats;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    try {
      final pending = await _api.getPendingModeration();
      final stats = await _api.getModerationStats();
      if (mounted) {
        setState(() {
          _pendingReports = pending?['reports'] ?? [];
          _stats = stats;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _moderateReport(String reportId, String action, String reason) async {
    final result = await _api.moderateReport(reportId, action, reason);
    if (mounted && result != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(action == 'approve' ? 'Reporte aprobado' : 'Reporte rechazado')),
      );
      _loadData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Panel de Admin'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadData),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Stats cards
                if (_stats != null) ...[
                  Row(
                    children: [
                      _statCard(c, Icons.pending, '${_stats!['pending_review']}', 'Pendientes', Colors.orange),
                      const SizedBox(width: 12),
                      _statCard(c, Icons.check_circle, '${_stats!['approved']}', 'Aprobados', Colors.green),
                      const SizedBox(width: 12),
                      _statCard(c, Icons.cancel, '${_stats!['rejected']}', 'Rechazados', Colors.red),
                    ],
                  ),
                  const SizedBox(height: 24),
                ],

                // Pending reports
                Text('Reportes pendientes (${_pendingReports.length})',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: c.onSurface)),
                const SizedBox(height: 12),
                if (_pendingReports.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(40),
                      child: Column(
                        children: [
                          Icon(Icons.check_circle_outline, size: 48, color: c.primary.withOpacity(0.5)),
                          const SizedBox(height: 16),
                          Text('No hay reportes pendientes', style: TextStyle(color: c.onSurface.withOpacity(0.5))),
                        ],
                      ),
                    ),
                  )
                else
                  ..._pendingReports.map((report) => _moderationCard(c, report)),
              ],
            ),
    );
  }

  Widget _statCard(BuildContext c, IconData icon, String value, String label, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 8),
            Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: c.onSurface)),
            Text(label, style: TextStyle(fontSize: 12, color: c.onSurface.withOpacity(0.6))),
          ],
        ),
      ),
    );
  }

  Widget _moderationCard(BuildContext c, dynamic report) {
    final category = report['category'] ?? 'Sin categoría';
    final location = report['location_name'] ?? 'Sin ubicación';
    final date = report['created_at'] ?? '';
    final imageUrl = report['image_url'] ?? '';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: c.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(category[0].toUpperCase() + category.substring(1),
                      style: TextStyle(fontWeight: FontWeight.w700, color: c.primary, fontSize: 12)),
                ),
                const Spacer(),
                Text(date.substring(0, 10), style: TextStyle(fontSize: 12, color: c.onSurface.withOpacity(0.5))),
              ],
            ),
            const SizedBox(height: 8),
            if (imageUrl.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(
                  '${_api.baseUrl}$imageUrl',
                  height: 150,
                  width: double.infinity,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    height: 150,
                    color: c.surfaceContainerHighest,
                    child: const Center(child: Icon(Icons.image_not_supported)),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.location_on, size: 16, color: c.onSurface.withOpacity(0.5)),
                const SizedBox(width: 4),
                Expanded(child: Text(location, style: TextStyle(fontSize: 13, color: c.onSurface.withOpacity(0.7)))),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _showRejectDialog(report['id']),
                    icon: const Icon(Icons.close, size: 18),
                    label: const Text('Rechazar'),
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _moderateReport(report['id'], 'approve', ''),
                    icon: const Icon(Icons.check, size: 18),
                    label: const Text('Aprobar'),
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showRejectDialog(String reportId) {
    final reasonController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rechazar reporte'),
        content: TextField(
          controller: reasonController,
          decoration: const InputDecoration(hintText: 'Razón (opcional)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _moderateReport(reportId, 'reject', reasonController.text);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Rechazar'),
          ),
        ],
      ),
    );
  }
}
