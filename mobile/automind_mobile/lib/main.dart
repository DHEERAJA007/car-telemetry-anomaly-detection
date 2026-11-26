import 'dart:async';

import 'package:flutter/material.dart';

import 'models/alert.dart';
import 'models/health_status.dart';
import 'screens/alerts_screen.dart';
import 'screens/assistant_screen.dart';
import 'screens/maintenance_screen.dart';
import 'screens/overview_screen.dart';
import 'services/api_service.dart';
import 'theme/app_theme.dart';
import 'widgets/app_header.dart';
import 'widgets/bottom_navigation.dart';

void main() {
  runApp(const AutoMindApp());
}

class AutoMindApp extends StatelessWidget {
  /// Injected in tests; the real app builds its own client.
  final ApiService? api;

  const AutoMindApp({super.key, this.api});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AutoMind AI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: HomeShell(api: api),
    );
  }
}

/// Four tabs in an [IndexedStack], so each keeps its state when switching.
class HomeShell extends StatefulWidget {
  final ApiService? api;

  const HomeShell({super.key, this.api});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final ApiService _api;
  late final bool _ownsApi;
  AppDestination _current = AppDestination.overview;
  int _alertCount = 0;
  HealthStatus _health = HealthStatus.checking;
  Timer? _healthTimer;

  final _alertsKey = GlobalKey<AlertsScreenState>();
  final _assistantKey = GlobalKey<AssistantScreenState>();
  final _overviewKey = GlobalKey<OverviewScreenState>();

  static const _titles = {
    AppDestination.overview: 'Overview',
    AppDestination.alerts: 'Alerts',
    AppDestination.maintenance: 'Maintenance',
    AppDestination.assistant: 'AI Assistant',
  };

  @override
  void initState() {
    super.initState();
    _ownsApi = widget.api == null;
    _api = widget.api ?? ApiService();
    _pingHealth();
    _healthTimer = Timer.periodic(const Duration(seconds: 10), (_) => _pingHealth());
  }

  @override
  void dispose() {
    _healthTimer?.cancel();
    if (_ownsApi) _api.dispose();
    super.dispose();
  }

  Future<void> _pingHealth() async {
    final health = await _api.fetchHealth();
    if (mounted) setState(() => _health = health);
  }

  void _select(AppDestination dest) => setState(() => _current = dest);

  /// Hand-off from an alert's "Ask AI": switch to the assistant tab and send.
  void _askAiAbout(Alert alert) {
    setState(() => _current = AppDestination.assistant);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _assistantKey.currentState?.prefillAndSend(alert.assistantQuestion);
    });
  }

  Future<void> _refreshCurrent() async {
    switch (_current) {
      case AppDestination.overview:
        await _overviewKey.currentState?.refresh();
      case AppDestination.alerts:
        await _alertsKey.currentState?.load();
      case AppDestination.maintenance:
      case AppDestination.assistant:
        break;
    }
    await _pingHealth();
  }

  @override
  Widget build(BuildContext context) {
    final screens = <Widget>[
      OverviewScreen(
        key: _overviewKey,
        api: _api,
        onSeeAlerts: () => _select(AppDestination.alerts),
      ),
      AlertsScreen(
        key: _alertsKey,
        api: _api,
        onCountChanged: (c) => setState(() => _alertCount = c),
        onAskAi: _askAiAbout,
      ),
      MaintenanceScreen(api: _api),
      AssistantScreen(key: _assistantKey, api: _api, health: _health),
    ];

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppHeader(
        title: _titles[_current]!,
        vehicleCode: _api.vehicleCode,
        health: _health,
        baseUrl: _api.baseUrl,
        onRefresh: _refreshCurrent,
      ),
      body: SafeArea(
        top: false,
        child: IndexedStack(
          index: _current.index,
          children: screens,
        ),
      ),
      bottomNavigationBar: AppBottomNavigation(
        current: _current,
        onSelect: _select,
        alertCount: _alertCount,
      ),
    );
  }
}
