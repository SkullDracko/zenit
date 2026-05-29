class Report {
  final String id;
  final String category;
  final double lat;
  final double lon;
  final String? predictedCategory;
  final double? priorityScore;
  final String? severityLabel;
  final String createdAt;
  final String imageUrl;
  final int voteCount;
  final String? description;
  final String? locationName;
  final String status;

  Report({
    required this.id,
    required this.category,
    required this.lat,
    required this.lon,
    this.predictedCategory,
    this.priorityScore,
    this.severityLabel,
    required this.createdAt,
    required this.imageUrl,
    this.voteCount = 0,
    this.description,
    this.locationName,
    this.status = 'pendiente',
  });

  factory Report.fromJson(Map<String, dynamic> json) {
    return Report(
      id: json['id'] as String,
      category: json['category'] as String,
      lat: (json['lat'] as num).toDouble(),
      lon: (json['lon'] as num).toDouble(),
      predictedCategory: json['predicted_category'] as String?,
      priorityScore: (json['priority_score'] as num?)?.toDouble(),
      severityLabel: json['severity_label'] as String?,
      createdAt: json['created_at'] as String,
      imageUrl: json['image_url'] as String? ?? '',
      voteCount: json['vote_count'] as int? ?? 0,
      description: json['description'] as String?,
      locationName: json['location_name'] as String?,
      status: json['status'] as String? ?? 'pendiente',
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'category': category,
    'lat': lat,
    'lon': lon,
    'predicted_category': predictedCategory,
    'priority_score': priorityScore,
    'severity_label': severityLabel,
    'created_at': createdAt,
    'image_url': imageUrl,
    'vote_count': voteCount,
    'description': description,
    'location_name': locationName,
    'status': status,
  };

  String get priorityColor {
    if (priorityScore == null) return 'gray';
    if (priorityScore! >= 70) return 'red';
    if (priorityScore! >= 40) return 'orange';
    return 'green';
  }

  String get formattedDate {
    final date = DateTime.tryParse(createdAt)?.toLocal();
    if (date == null) return createdAt;
    final now = DateTime.now();
    final diff = now.difference(date);
    if (diff.isNegative) return 'recién';
    if (diff.inMinutes < 1) return 'recién';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min atrás';
    if (diff.inHours < 24) return '${diff.inHours} h atrás';
    if (diff.inDays < 7) return '${diff.inDays} d atrás';
    return '${date.day}/${date.month}/${date.year}';
  }
}
