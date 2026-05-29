import 'package:flutter/material.dart';
import '../models/report.dart';
import '../models/comment.dart';
import '../services/api_service.dart';
import '../main.dart';

class ReportDetailScreen extends StatefulWidget {
  final Report report;

  const ReportDetailScreen({super.key, required this.report});

  @override
  State<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends State<ReportDetailScreen> {
  final _apiService = ApiService();
  final _commentController = TextEditingController();

  Report? _report;
  List<Comment> _comments = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _report = widget.report;
    _loadData();
  }

  Future<void> _loadData() async {
    final report = await _apiService.getReport(widget.report.id);
    final comments = await _apiService.getComments(widget.report.id);
    if (mounted) {
      setState(() {
        _report = report ?? widget.report;
        _comments = comments;
        _isLoading = false;
      });
    }
  }

  Future<void> _vote(int value) async {
    final result = await _apiService.voteReport(widget.report.id, value);
    if (result != null && mounted) setState(() => _report = result);
  }

  Future<void> _sendComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;
    _commentController.clear();
    final comment = await _apiService.addComment(widget.report.id, text);
    if (comment != null && mounted) setState(() => _comments.insert(0, comment));
  }

  Future<void> _changeStatus(String status) async {
    final result = await _apiService.updateReportStatus(widget.report.id, status);
    if (result != null && mounted) {
      setState(() => _report = result);
      if (status == 'resuelto') {
        Future.delayed(const Duration(milliseconds: 800), () {
          if (mounted) Navigator.pop(context, true);
        });
      }
    }
  }

  Color _severityColor(String? label) {
    switch (label) {
      case 'alta': return Colors.red;
      case 'media': return Colors.orange;
      case 'baja': return Colors.green;
      default: return Colors.grey;
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'pendiente': return Colors.orange;
      case 'en_proceso': return Colors.blue;
      case 'resuelto': return Colors.green;
      default: return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _report ?? widget.report;
    final c = context;

    return Scaffold(
      appBar: AppBar(title: const Text('Detalle de Reporte')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Image
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: r.imageUrl.isNotEmpty
                        ? Image.network(
                            '${_apiService.baseUrl}${r.imageUrl}',
                            width: double.infinity,
                            height: 250,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Container(
                              height: 200,
                              color: Colors.grey[300],
                              child: const Icon(Icons.image_not_supported, size: 50),
                            ),
                          )
                        : Container(height: 200, color: Colors.grey[300]),
                  ),
                  const SizedBox(height: 16),

                  // Info Header
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: c.primary.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          (r.predictedCategory ?? r.category).toUpperCase(),
                          style: TextStyle(fontWeight: FontWeight.bold, color: c.primary, fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _statusBadge(r.status),
                      const Spacer(),
                      if (r.priorityScore != null)
                        Text('P: ${r.priorityScore!.round()}',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    ],
                  ),
                  const SizedBox(height: 12),

                  Text(r.locationName ?? 'Ubicación sin nombre',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  Text(r.formattedDate, style: TextStyle(color: Colors.grey[600])),
                  const SizedBox(height: 16),

                  // Actions (Status change)
                  if (r.status != 'resuelto')
                    Row(
                      children: [
                        if (r.status != 'en_proceso')
                          _actionButton('En proceso', Colors.blue, () => _changeStatus('en_proceso')),
                        const SizedBox(width: 8),
                        _actionButton('Resolver', Colors.green, () => _changeStatus('resuelto')),
                      ],
                    ),
                  const SizedBox(height: 24),

                  // Voting Section
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 5)],
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.thumb_up_alt_outlined, size: 30),
                          onPressed: () => _vote(1),
                          color: Colors.green,
                        ),
                        Text('${r.voteCount}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                        IconButton(
                          icon: const Icon(Icons.thumb_down_alt_outlined, size: 30),
                          onPressed: () => _vote(-1),
                          color: Colors.red,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Comments
                  const Text('Comentarios', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _commentController,
                          decoration: const InputDecoration(hintText: 'Añadir comentario...'),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.send),
                        onPressed: _sendComment,
                        color: c.primary,
                      )
                    ],
                  ),
                  const SizedBox(height: 16),
                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: _comments.length,
                    itemBuilder: (ctx, i) {
                      final cm = _comments[i];
                      return ListTile(
                        leading: CircleAvatar(child: Text(cm.author[0])),
                        title: Text(cm.author, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(cm.content),
                        trailing: Text(cm.formattedDate, style: const TextStyle(fontSize: 10)),
                      );
                    },
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
    );
  }

  Widget _statusBadge(String status) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: _statusColor(status).withOpacity(0.2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(status.toUpperCase(), style: TextStyle(color: _statusColor(status), fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }

  Widget _actionButton(String label, Color color, VoidCallback onTap) {
    return Expanded(
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(backgroundColor: color),
        onPressed: onTap,
        child: Text(label, style: const TextStyle(color: Colors.white)),
      ),
    );
  }
}
