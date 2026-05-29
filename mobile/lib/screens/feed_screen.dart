import 'package:flutter/material.dart';
import '../models/report.dart';
import '../services/api_service.dart';
import '../widgets/empty_state.dart';
import '../widgets/shimmer_loading.dart';
import '../main.dart';
import 'report_detail_screen.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  final _api = ApiService();
  List<Report> _reports = [];
  bool _loading = true;
  String _filter = 'todas';
  String _statusFilter = 'todas';

  static const _categories = [
    'todas', 'bache', 'luminaria', 'banqueta', 'senal',
    'basura', 'arbol', 'agua', 'drenaje', 'grafiti', 'otro',
  ];

  static const _statuses = [
    {'key': 'todas', 'label': 'Todos', 'icon': Icons.list_alt},
    {'key': 'pendiente', 'label': 'Pendiente', 'icon': Icons.schedule, 'color': Colors.orange},
    {'key': 'en_proceso', 'label': 'En proceso', 'icon': Icons.engineering, 'color': Colors.blue},
    {'key': 'resuelto', 'label': 'Resuelto', 'icon': Icons.check_circle, 'color': Colors.green},
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final reports = await _api.getReports();
    if (mounted) setState(() { _reports = reports; _loading = false; });
  }

  List<Report> get _filtered {
    var list = _reports;
    if (_filter != 'todas') {
      list = list.where((r) =>
          r.category == _filter || r.predictedCategory == _filter).toList();
    }
    if (_statusFilter != 'todas') {
      list = list.where((r) => r.status == _statusFilter).toList();
    }
    return list;
  }

  Color _catColor(String cat) {
    const colors = {
      'bache': Color(0xFFd62828), 'luminaria': Color(0xFFf77f00),
      'banqueta': Color(0xFFe85d04), 'senal': Color(0xFFe63946),
      'basura': Color(0xFF6c757d), 'arbol': Color(0xFF2d6a4f),
      'agua': Color(0xFF0077b6), 'drenaje': Color(0xFF5c4d7d),
      'grafiti': Color(0xFF9c89b8), 'otro': Color(0xFF495057),
    };
    return colors[cat] ?? Colors.grey;
  }

  @override
  Widget build(BuildContext context) {
    final c = context;
    final filtered = _filtered;

    return Scaffold(
      appBar: AppBar(title: const Text('Reportes')),
      body: Column(
        children: [
          // Filter Row
          SizedBox(
            height: 50,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (ctx, i) {
                final cat = _categories[i];
                final isSelected = _filter == cat;
                return ChoiceChip(
                  label: Text(cat.toUpperCase()),
                  selected: isSelected,
                  onSelected: (v) => setState(() => _filter = cat),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: filtered.length,
                      itemBuilder: (ctx, i) {
                        final r = filtered[i];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          child: ListTile(
                            onTap: () async {
                              await Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => ReportDetailScreen(report: r)),
                              );
                              _load();
                            },
                            leading: r.imageUrl.isNotEmpty
                                ? Image.network(
                                    '${_api.baseUrl}${r.imageUrl}',
                                    width: 50, height: 50, fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const Icon(Icons.image),
                                  )
                                : const Icon(Icons.image),
                            title: Text(r.locationName ?? 'Ubicación registrada'),
                            subtitle: Text('${r.category.toUpperCase()} • ${r.formattedDate}'),
                            trailing: r.priorityScore != null
                              ? CircleAvatar(child: Text(r.priorityScore!.round().toString(), style: const TextStyle(fontSize: 10)))
                              : null,
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
