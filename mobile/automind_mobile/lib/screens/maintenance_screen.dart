import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../models/maintenance_record.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/section_header.dart';
import '../widgets/state_views.dart';
import '../widgets/status_badge.dart';

/// Service history and a bottom-sheet form to add records.
class MaintenanceScreen extends StatefulWidget {
  final ApiService api;
  const MaintenanceScreen({super.key, required this.api});

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen>
    with AutomaticKeepAliveClientMixin {
  List<MaintenanceRecord> _records = const [];
  bool _loading = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final records = await widget.api.fetchMaintenance();
      if (!mounted) return;
      setState(() {
        _records = records;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _openForm() async {
    final created = await showModalBottomSheet<MaintenanceRecord>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MaintenanceForm(api: widget.api),
    );
    if (created != null && mounted) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(
          content: Text('Record #${created.id} saved to SQLite.'),
          backgroundColor: AppColors.surfaceContainerHigh,
          behavior: SnackBarBehavior.floating,
        ));
      // Reload so the list uses the server's order (newest service date first).
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading) return const LoadingView();
    if (_error != null) return ErrorView(message: _error!, onRetry: _load);

    // Care guide p.5: engine oil and filter every 12 months or 15,000 km.
    MaintenanceRecord? lastOil;
    for (final r in _records) {
      if ('${r.serviceType} ${r.notes ?? ''}'.toLowerCase().contains('oil')) {
        lastOil = r;
        break;
      }
    }

    return RefreshIndicator(
      color: AppColors.secondary,
      backgroundColor: AppColors.surfaceContainer,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
            AppSpacing.margin, AppSpacing.md, AppSpacing.margin, AppSpacing.xl),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Maintenance Records',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(Icons.circle,
                            size: 6, color: AppColors.secondary),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '${widget.api.vehicleCode} • SQLite Service History',
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(color: AppColors.secondary),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              FilledButton.icon(
                onPressed: _openForm,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primaryContainer,
                  foregroundColor: AppColors.onPrimaryContainer,
                ),
                icon: const Icon(Icons.add_circle_outline, size: 18),
                label: const Text('Log New'),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          _kpiStrip(context, lastOil),
          const SizedBox(height: AppSpacing.md),
          SectionHeader(
            icon: Icons.history_edu,
            title: 'Service History',
            iconColor: AppColors.primaryContainer,
            trailing: '${_records.length} RECORD${_records.length == 1 ? '' : 'S'}',
          ),
          const SizedBox(height: AppSpacing.sm),
          if (_records.isEmpty)
            const EmptyView(
                icon: Icons.build_circle_outlined,
                message: 'No service records yet. Tap "Log New" to add one.')
          else
            ..._records.asMap().entries.map((e) => Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.md),
                  child: _timelineItem(context, e.value, e.key),
                )),
        ],
      ),
    );
  }

  Widget _kpiStrip(BuildContext context, MaintenanceRecord? lastOil) {
    Widget kpi(String label, String value, String sub, Color color,
        IconData icon) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            color: AppColors.surfaceContainer,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(label,
                        style: AppTextStyles.telemetryUnit,
                        overflow: TextOverflow.ellipsis),
                  ),
                  Icon(icon, size: 14, color: color),
                ],
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value,
                    style: AppTextStyles.telemetryValue.copyWith(color: color)),
              ),
              Text(sub,
                  style: Theme.of(context).textTheme.labelSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      );
    }

    final oilDueDate = lastOil == null
        ? null
        : DateTime(lastOil.serviceDate.year + 1, lastOil.serviceDate.month,
            lastOil.serviceDate.day);
    final overdue = oilDueDate != null && oilDueDate.isBefore(DateTime.now());
    final last = _records.isNotEmpty ? _records.first : null;

    return Row(
      children: [
        kpi(
            'OIL DUE',
            lastOil == null ? '—' : '${lastOil.odometerKm + 15000}',
            oilDueDate == null
                ? 'no oil service'
                : 'km or ${_date(oilDueDate)}${overdue ? ' (OVERDUE)' : ''}',
            overdue ? AppColors.error : AppColors.secondary,
            Icons.update),
        const SizedBox(width: AppSpacing.xs),
        kpi('RECORDS', '${_records.length}', 'In SQLite', AppColors.onSurface,
            Icons.verified),
        const SizedBox(width: AppSpacing.xs),
        kpi('LAST SERVICE', last == null ? '—' : _date(last.serviceDate),
            last?.serviceType ?? 'none yet', AppColors.tertiary, Icons.event_available),
      ],
    );
  }

  Widget _timelineItem(BuildContext context, MaintenanceRecord r, int index) {
    final accent = index == 0
        ? AppColors.primaryContainer
        : index == 1
            ? AppColors.secondaryContainer
            : AppColors.surfaceContainerHighest;
    final titleColor = index == 0
        ? AppColors.primary
        : index == 1
            ? AppColors.secondary
            : AppColors.onSurface;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: accent),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text('${r.odometerKm} KM',
                                  style: AppTextStyles.telemetryValue),
                              const SizedBox(width: AppSpacing.xs),
                              Text(_date(r.serviceDate),
                                  style: Theme.of(context).textTheme.labelSmall),
                            ],
                          ),
                        ),
                        StatusBadge(
                          label: '#SR-${r.id}',
                          color: AppColors.tertiary,
                          showDot: false,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(r.serviceType,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(color: titleColor)),
                    if (r.notes != null && r.notes!.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceContainerLowest,
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.water_drop_outlined,
                                size: 16, color: AppColors.secondary),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Text(r.notes!,
                                  style:
                                      Theme.of(context).textTheme.bodySmall),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (r.technician != null && r.technician!.isNotEmpty)
                          Flexible(
                            child: Row(
                              children: [
                                const Icon(Icons.circle,
                                    size: 6, color: AppColors.tertiary),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(r.technician!,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall,
                                      overflow: TextOverflow.ellipsis),
                                ),
                              ],
                            ),
                          )
                        else
                          const SizedBox.shrink(),
                        Row(
                          children: [
                            const Icon(Icons.done_all,
                                size: 13, color: AppColors.tertiary),
                            const SizedBox(width: 4),
                            Text('Saved in SQLite',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(color: AppColors.tertiary)),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _date(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
}

/// Bottom-sheet form that posts a new maintenance record.
class _MaintenanceForm extends StatefulWidget {
  final ApiService api;
  const _MaintenanceForm({required this.api});

  @override
  State<_MaintenanceForm> createState() => _MaintenanceFormState();
}

class _MaintenanceFormState extends State<_MaintenanceForm> {
  final _formKey = GlobalKey<FormState>();
  final _odometer = TextEditingController();
  final _technician = TextEditingController();
  final _notes = TextEditingController();

  static const _categories = [
    'Oil & Filter',
    'Brake Service',
    'Engine Tune-Up',
    'Coolant Flush',
    'Tyre Rotation',
    'Battery Check',
  ];
  String _category = _categories.first;
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _submitError;

  @override
  void dispose() {
    _odometer.dispose();
    _technician.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _submitError = null;
    });
    final record = NewMaintenanceRecord(
      serviceDate: _date,
      odometerKm: int.parse(_odometer.text.trim()),
      serviceType: _category,
      technician: _technician.text.trim().isEmpty ? null : _technician.text.trim(),
      notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
    );
    try {
      final created = await widget.api.createMaintenance(record);
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _submitError = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.surfaceContainerHigh,
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        padding: const EdgeInsets.all(AppSpacing.md),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Add Maintenance Record',
                              style: Theme.of(context).textTheme.titleMedium),
                          Text('POST /api/vehicles/${widget.api.vehicleCode}/maintenance',
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(color: AppColors.secondary)),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close,
                          color: AppColors.onSurfaceVariant),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: _field(
                        label: 'SERVICE DATE',
                        child: InkWell(
                          onTap: _pickDate,
                          child: Row(
                            children: [
                              const Icon(Icons.calendar_today,
                                  size: 16, color: AppColors.onSurfaceVariant),
                              const SizedBox(width: 6),
                              Text(DateFormat('yyyy-MM-dd').format(_date),
                                  style: AppTextStyles.telemetryValue
                                      .copyWith(fontSize: 13)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: _field(
                        label: 'ODOMETER (KM)',
                        child: TextFormField(
                          controller: _odometer,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          style: AppTextStyles.telemetryValue
                              .copyWith(fontSize: 13),
                          decoration: _inputDecoration('e.g. 14980'),
                          validator: (v) {
                            final n = int.tryParse((v ?? '').trim());
                            if (n == null) return 'Required';
                            if (n < 0 || n > 2000000) return '0–2,000,000';
                            return null;
                          },
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                const Text('SERVICE CATEGORY', style: AppTextStyles.telemetryUnit),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: _categories.map((c) {
                    final selected = c == _category;
                    return ChoiceChip(
                      label: Text(c.toUpperCase()),
                      selected: selected,
                      showCheckmark: false,
                      labelStyle: TextStyle(
                        fontFamily: AppFonts.mono,
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: selected
                            ? AppColors.onPrimaryContainer
                            : AppColors.onSurfaceVariant,
                      ),
                      backgroundColor: AppColors.surfaceContainerLowest,
                      selectedColor: AppColors.primaryContainer,
                      side: BorderSide.none,
                      onSelected: (_) => setState(() => _category = c),
                    );
                  }).toList(),
                ),
                const SizedBox(height: AppSpacing.sm),
                _field(
                  label: 'TECHNICIAN / BAY',
                  child: TextFormField(
                    controller: _technician,
                    maxLength: 100, // backend limit
                    style: Theme.of(context).textTheme.bodyMedium,
                    decoration: _inputDecoration('e.g. Bay #2 — A. Sharma'),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                _field(
                  label: 'SERVICE NOTES',
                  child: TextFormField(
                    controller: _notes,
                    maxLines: 3,
                    maxLength: 2000, // backend limit
                    style: Theme.of(context).textTheme.bodyMedium,
                    decoration: _inputDecoration(
                        'Describe work performed, parts replaced, follow-up checks…'),
                  ),
                ),
                if (_submitError != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: AppColors.errorContainer.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline,
                            size: 16, color: AppColors.error),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(_submitError!,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: AppColors.onErrorContainer)),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _saving ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primaryContainer,
                          foregroundColor: AppColors.onPrimaryContainer,
                          minimumSize: const Size.fromHeight(46),
                        ),
                        icon: _saving
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.cloud_upload_outlined, size: 18),
                        label: Text(_saving ? 'Storing…' : 'Save Record'),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    TextButton(
                      onPressed: _saving ? null : () => Navigator.of(context).pop(),
                      child: const Text('Cancel',
                          style: TextStyle(color: AppColors.onSurfaceVariant)),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _field({required String label, required Widget child}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTextStyles.telemetryUnit),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: child,
        ),
      ],
    );
  }

  InputDecoration _inputDecoration(String hint) => InputDecoration(
        isDense: true,
        border: InputBorder.none,
        hintText: hint,
        hintStyle: const TextStyle(
            color: AppColors.onSurfaceVariant, fontSize: 13),
      );
}
