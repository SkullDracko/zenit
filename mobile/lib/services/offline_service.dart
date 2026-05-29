import 'dart:convert';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/report.dart';

class OfflineService {
  static final OfflineService _instance = OfflineService._internal();
  factory OfflineService() => _instance;
  OfflineService._internal();

  final Connectivity _connectivity = Connectivity();
  bool _isOffline = false;
  bool get isOffline => _isOffline;

  final List<Map<String, dynamic>> _pendingReports = [];
  List<Map<String, dynamic>> get pendingReports => _pendingReports;

  Future<void> init() async {
    final result = await _connectivity.checkConnectivity();
    _isOffline = result == ConnectivityResult.none;
    _connectivity.onConnectivityChanged.listen((result) {
      _isOffline = result == ConnectivityResult.none;
    });
    await _loadPendingReports();
  }

  Future<void> _loadPendingReports() async {
    final prefs = await SharedPreferences.getInstance();
    final data = prefs.getString('pending_reports');
    if (data != null) {
      final List<dynamic> decoded = jsonDecode(data);
      _pendingReports.clear();
      _pendingReports.addAll(decoded.cast<Map<String, dynamic>>());
    }
  }

  Future<void> _savePendingReports() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pending_reports', jsonEncode(_pendingReports));
  }

  Future<void> queueReport(Map<String, dynamic> reportData) async {
    _pendingReports.add({
      ...reportData,
      'queued_at': DateTime.now().toIso8601String(),
    });
    await _savePendingReports();
  }

  Future<void> removePendingReport(int index) async {
    if (index >= 0 && index < _pendingReports.length) {
      _pendingReports.removeAt(index);
      await _savePendingReports();
    }
  }

  Future<void> clearPendingReports() async {
    _pendingReports.clear();
    await _savePendingReports();
  }

  Future<List<Report>> getCachedReports() async {
    final prefs = await SharedPreferences.getInstance();
    final data = prefs.getString('cached_reports');
    if (data != null) {
      final List<dynamic> decoded = jsonDecode(data);
      return decoded.map((json) => Report.fromJson(json)).toList();
    }
    return [];
  }

  Future<void> cacheReports(List<Report> reports) async {
    final prefs = await SharedPreferences.getInstance();
    final data = jsonEncode(reports.map((r) => r.toJson()).toList());
    await prefs.setString('cached_reports', data);
  }
}
