import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/report.dart';
import '../models/comment.dart';
import 'offline_service.dart';

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;

  static const String _baseUrlKey = 'api_base_url';
  static const String _deviceIdKey = 'device_id';
  static String get _defaultBaseUrl {
    return 'http://172.20.10.8:8000';
  }

  String _baseUrl = _defaultBaseUrl;
  String _deviceId = '';
  final OfflineService _offlineService = OfflineService();
  bool _isInitialized = false;

  ApiService._internal();

  Future<void> init() async {
    if (_isInitialized) return;
    final prefs = await SharedPreferences.getInstance();
    _baseUrl = prefs.getString(_baseUrlKey) ?? _defaultBaseUrl;
    _deviceId = prefs.getString(_deviceIdKey) ?? '';
    if (_deviceId.isEmpty) {
      final rand = Random();
      _deviceId = '${DateTime.now().millisecondsSinceEpoch}_${rand.nextInt(99999)}';
      await prefs.setString(_deviceIdKey, _deviceId);
    }
    _isInitialized = true;
    print('ApiService initialized with baseUrl: $_baseUrl');
  }

  Future<void> _ensureInitialized() async {
    if (!_isInitialized) await init();
  }

  Future<void> setBaseUrl(String url) async {
    _baseUrl = url;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_baseUrlKey, url);
  }

  String get baseUrl => _baseUrl;

  Future<Map<String, dynamic>?> getStats() async {
    await _ensureInitialized();
    try {
      final response = await http.get(Uri.parse('$_baseUrl/api/stats'));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (e) {
      print('Error fetching stats: $e');
    }
    return null;
  }

  Future<String?> reverseGeocode(double lat, double lon) async {
    await _ensureInitialized();
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/api/geocode/reverse?lat=$lat&lon=$lon'),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final address = data['address'] as String?;
        if (address != null && address.isNotEmpty) return address;
      }
    } catch (e) {
      print('Error reverse geocoding: $e');
    }
    return null;
  }

  Future<List<Report>> getReports({int limit = 100, int offset = 0}) async {
    await _ensureInitialized();
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/api/reports?limit=$limit&offset=$offset'),
      );
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final List<dynamic> reportsJson = data['reports'];
        return reportsJson.map((json) => Report.fromJson(json)).toList();
      }
    } catch (e) {
      print('Error fetching reports: $e');
    }
    return [];
  }

  Future<Report?> getReport(String id) async {
    await _ensureInitialized();
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/api/reports/$id'),
      );
      if (response.statusCode == 200) {
        return Report.fromJson(jsonDecode(response.body));
      }
    } catch (e) {
      print('Error fetching report: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> createReport({
    required Uint8List imageBytes,
    required String category,
    required double lat,
    required double lon,
    String filename = 'photo.jpg',
    double trafficFlow = 0.5,
  }) async {
    await _ensureInitialized();
    // If offline, queue the report
    if (_offlineService.isOffline) {
      await _offlineService.queueReport({
        'imageBytes': base64Encode(imageBytes),
        'category': category,
        'lat': lat,
        'lon': lon,
        'filename': filename,
        'traffic_flow': trafficFlow,
      });
      return {'queued': true, 'message': 'Reporte guardado offline'};
    }

    try {
      final uri = Uri.parse('$_baseUrl/api/reports');
      final request = http.MultipartRequest('POST', uri);

      request.fields['category'] = category;
      request.fields['lat'] = lat.toString();
      request.fields['lon'] = lon.toString();
      request.fields['traffic_flow'] = trafficFlow.toString();

      request.files.add(
        http.MultipartFile.fromBytes(
          'image',
          imageBytes,
          filename: filename,
          contentType: MediaType('image', 'jpeg'),
        ),
      );

      final streamedResponse = await request.send();
      final response = await http.Response.fromStream(streamedResponse);

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      } else if (response.statusCode == 409) {
        final body = jsonDecode(response.body);
        throw DuplicateReportException(body['detail'] ?? {});
      } else {
        print('Upload failed: ${response.statusCode} ${response.body}');
      }
    } on DuplicateReportException {
      rethrow;
    } catch (e) {
      print('Error creating report: $e');
    }
    return null;
  }

  Future<void> syncPendingReports() async {
    await _ensureInitialized();
    if (_offlineService.isOffline || _offlineService.pendingReports.isEmpty) return;

    final pending = List<Map<String, dynamic>>.from(_offlineService.pendingReports);
    for (int i = 0; i < pending.length; i++) {
      final report = pending[i];
      try {
        final imageBytes = base64Decode(report['imageBytes']);
        final result = await createReport(
          imageBytes: imageBytes,
          category: report['category'],
          lat: report['lat'],
          lon: report['lon'],
          filename: report['filename'] ?? 'photo.jpg',
          trafficFlow: report['traffic_flow'] ?? 0.5,
        );
        if (result != null && result['queued'] != true) {
          await _offlineService.removePendingReport(0);
        }
      } catch (e) {
        print('Error syncing report: $e');
        break;
      }
    }
  }

  Future<Report?> voteReport(String reportId, int value) async {
    await _ensureInitialized();
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/api/reports/$reportId/vote'),
        headers: {
          'Content-Type': 'application/json',
          'X-Device-ID': _deviceId,
        },
        body: jsonEncode({'value': value}),
      );
      if (response.statusCode == 200) {
        return Report.fromJson(jsonDecode(response.body));
      } else {
        print('Vote failed: ${response.statusCode} ${response.body}');
      }
    } catch (e) {
      print('Error voting: $e');
    }
    return null;
  }

  Future<List<Comment>> getComments(String reportId) async {
    await _ensureInitialized();
    try {
      final response = await http.get(
        Uri.parse('$_baseUrl/api/reports/$reportId/comments'),
      );
      if (response.statusCode == 200) {
        final List<dynamic> commentsJson = jsonDecode(response.body);
        return commentsJson.map((json) => Comment.fromJson(json)).toList();
      }
    } catch (e) {
      print('Error fetching comments: $e');
    }
    return [];
  }

  Future<Comment?> addComment(String reportId, String content,
      {String author = 'Anónimo'}) async {
    await _ensureInitialized();
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/api/reports/$reportId/comments'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'content': content, 'author': author}),
      );
      if (response.statusCode == 200) {
        return Comment.fromJson(jsonDecode(response.body));
      }
    } catch (e) {
      print('Error adding comment: $e');
    }
    return null;
  }

  Future<Report?> updateReportStatus(String reportId, String status) async {
    await _ensureInitialized();
    try {
      final response = await http.patch(
        Uri.parse('$_baseUrl/api/reports/$reportId/status'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'status': status}),
      );
      if (response.statusCode == 200) {
        return Report.fromJson(jsonDecode(response.body));
      }
    } catch (e) {
      print('Error updating status: $e');
    }
    return null;
  }

  Future<bool> checkHealth() async {
    await _ensureInitialized();
    try {
      final response = await http
          .get(Uri.parse('$_baseUrl/api/health'))
          .timeout(const Duration(seconds: 5));
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }

  Future<Map<String, dynamic>?> classifyImage(Uint8List imageBytes, String filename) async {
    await _ensureInitialized();
    try {
      print('Calling classifyImage at $_baseUrl/api/reports/classify');
      final uri = Uri.parse('$_baseUrl/api/reports/classify');
      final request = http.MultipartRequest('POST', uri);

      request.files.add(
        http.MultipartFile.fromBytes(
          'image',
          imageBytes,
          filename: filename,
          contentType: MediaType('image', 'jpeg'),
        ),
      );

      final streamedResponse = await request.send().timeout(const Duration(seconds: 60));
      final response = await http.Response.fromStream(streamedResponse);

      print('Classify response: ${response.statusCode}');

      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        return {
          'error': 'Servidor respondió con código ${response.statusCode}',
          'details': response.body
        };
      }
    } catch (e) {
      print('Error classifying image: $e');
      return {
        'error': 'Error de conexión',
        'details': e.toString()
      };
    }
  }

  Future<Map<String, dynamic>?> retrainModel() async {
    await _ensureInitialized();
    try {
      final response = await http.post(Uri.parse('$_baseUrl/api/reports/retrain'));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (e) {
      print('Error retraining model: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> getPendingModeration() async {
    await _ensureInitialized();
    try {
      final response = await http.get(Uri.parse('$_baseUrl/api/reports/moderation/pending'));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (e) {
      print('Error getting pending moderation: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> getModerationStats() async {
    await _ensureInitialized();
    try {
      final response = await http.get(Uri.parse('$_baseUrl/api/reports/moderation/stats'));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (e) {
      print('Error getting moderation stats: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> moderateReport(String reportId, String action, String reason) async {
    await _ensureInitialized();
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/api/reports/$reportId/moderate'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': action, 'reason': reason}),
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
    } catch (e) {
      print('Error moderating report: $e');
    }
    return null;
  }
}

class DuplicateReportException implements Exception {
  final Map<String, dynamic> detail;
  DuplicateReportException(this.detail);

  List<dynamic> get duplicates => detail['duplicates'] ?? [];
  String get message => detail['message'] ?? 'Ya existe un reporte similar cerca';

  @override
  String toString() => message;
}
