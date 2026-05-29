class Comment {
  final int id;
  final String reportId;
  final String author;
  final String content;
  final String createdAt;

  Comment({
    required this.id,
    required this.reportId,
    required this.author,
    required this.content,
    required this.createdAt,
  });

  factory Comment.fromJson(Map<String, dynamic> json) {
    return Comment(
      id: json['id'] as int,
      reportId: json['report_id'] as String,
      author: json['author'] as String? ?? 'Anónimo',
      content: json['content'] as String,
      createdAt: json['created_at'] as String,
    );
  }

  String get formattedDate {
    final date = DateTime.tryParse(createdAt);
    if (date == null) return createdAt;
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.inMinutes < 1) return 'Ahora';
    if (diff.inHours < 1) return '${diff.inMinutes} min';
    if (diff.inDays < 1) return '${diff.inHours} h';
    return '${diff.inDays} d';
  }
}
