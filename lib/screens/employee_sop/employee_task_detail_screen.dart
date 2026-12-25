// lib/screens/employee_sop/employee_task_detail_screen.dart
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/api_service.dart';
import 'task_info_sheet.dart';

class EmployeeTaskDetailScreen extends StatefulWidget {
  final int taskId;
  final String employeeId;
  final String completionDate;
  final String taskType;
  final int initialKraIndex;
  final int? timezoneId;
  // String task_time_id (e.g. "TTID_30012") — sent alongside timezone_id so the
  // API can unambiguously resolve the task_time row for non-SOP tasks where the
  // integer timezone_id can coincide with the task's own id.
  final String? taskTimeId;
  const EmployeeTaskDetailScreen({
    super.key,
    required this.taskId,
    required this.employeeId,
    required this.completionDate,
    required this.taskType,
    this.initialKraIndex = 0,
    this.timezoneId,
    this.taskTimeId,
  });

  @override
  State<EmployeeTaskDetailScreen> createState() =>
      _EmployeeTaskDetailScreenState();
}

class _EmployeeTaskDetailScreenState extends State<EmployeeTaskDetailScreen>
    with SingleTickerProviderStateMixin {
  final ApiService _apiService = ApiService();

  // ── State ──────────────────────────────────────────────────────────────────
  Map<String, dynamic> _data = {};
  bool _isLoading = true;
  String _errorMessage = '';

  // KRA navigation
  int _activeKraIndex = 0;

  // Body scroll controller (used to jump to top on KRA change)
  final ScrollController _bodyScrollCtrl = ScrollController();

  // Approval decisions: kraId -> kpiId -> { decision, score_id, selected_score }
  final Map<String, Map<String, Map<String, dynamic>>> _decisions = {};

  // Admin's in-progress score selection (before clicking Approve)
  // kraId -> kpiId -> { score_id, selected_score, label, is_override }
  final Map<String, Map<String, Map<String, dynamic>>> _selectedScores = {};

  // Non-SOP score controller
  final TextEditingController _nonSopScoreCtrl = TextEditingController();

  // Admin comment controller
  final TextEditingController _adminCommentCtrl = TextEditingController();

  // Pending task update controllers
  final TextEditingController _pendingDescCtrl = TextEditingController();

  // Submit state
  bool _isSubmitting = false;
  bool _isSubmittingNonSop = false;
  bool _isSubmittingComment = false;
  bool _isSubmittingPendingUpdate = false;

  // Edit approved state
  bool _isEditingApproved = false;
  String _originalApprovedAt = '';
  bool get _canEditApproved {
    if (_originalApprovedAt.isEmpty) return false;
    try {
      final approvedDateTime = DateTime.parse(
        _originalApprovedAt.replaceFirst(' ', 'T'),
      );
      final now = DateTime.now();
      final diff = now.difference(approvedDateTime);
      return diff.inMinutes <= 60; // Within 1 hour
    } catch (_) {
      return false;
    }
  }

  // ── Design tokens (increased font sizes) ──────────────────────────────────────────
  static const double _fontSizeBase = 14;
  static const double _fontSizeSmall = 12;
  static const double _fontSizeMedium = 15;
  static const double _fontSizeLarge = 17;
  static const double _fontSizeTitle = 18;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _success = Color(0xFF10B981);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _primary = Color(0xFF6366F1);
  static const Color _orange = Color(0xFFF97316);
  static const Color _purple = Color(0xFF8B5CF6);
  static const Color _teal = Color(0xFF14B8A6);

  // ── Computed helpers ───────────────────────────────────────────────────────
  bool get _isSop => _data['type'] == 'sop';

  Map<String, dynamic> get _todayStatus =>
      Map<String, dynamic>.from(_data['today_status'] ?? {});

  String get _taskStatus => _todayStatus['task_status'] ?? '';

  List<Map<String, dynamic>> get _kras =>
      List<Map<String, dynamic>>.from(_data['key_result_areas'] ?? []);

  // task_time_id lives at root _data level for non-SOP; _todayStatus for SOP
  String get _taskTimeId =>
      (_data['task_time_id'] ?? _todayStatus['task_time_id'])?.toString() ?? '';

  bool get _isPendingApproval {
    // Primary: use explicit task_status if present
    if (_taskStatus == 'submitted_pending_approval') return true;
    if (_taskStatus.isNotEmpty) return false;

    // Fallback for non-SOP tasks where task_status may be absent from API:
    // Treat as pending if not yet approved and employee has submitted (completion > 0%)
    if (!_isSop && !_isApproved) {
      final pct = _parsePercentage(_todayStatus['completion_percentage']);
      return pct > 0;
    }
    return false;
  }

  bool get _isApproved => _todayStatus['is_approved'] == true;

  // Pending = SOP task not yet submitted for approval (not_started or draft_incomplete)
  bool get _isDraftIncomplete =>
      _taskStatus == 'not_started' || _taskStatus == 'draft_incomplete';

  // True when employee has NOT submitted AND admin has NOT yet reviewed via snapshot.
  // Matches the list screen's _isPendingNotApproved logic exactly.
  bool get _isPendingNotApproved =>
      (_todayStatus['is_pending'] == true || _isDraftIncomplete) &&
          !_isApproved;

  // Snapshot description = admin comment left on a pending task via the snapshot table.
  // Mirrors widget.task['snapshot_description'] in the list screen.
  String? get _snapshotDescription {
    final v = _todayStatus['snapshot_description']?.toString().trim() ?? '';
    return v.isNotEmpty ? v : null;
  }

  String? get _snapshotApprovedPct {
    final v =
        _todayStatus['snapshot_approved_percentage']?.toString().trim() ?? '';
    return v.isNotEmpty ? v : null;
  }

  // ── Lifecycle ──────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _activeKraIndex = widget.initialKraIndex;
    _loadDetail();
  }

  @override
  void dispose() {
    _bodyScrollCtrl.dispose();
    _nonSopScoreCtrl.dispose();
    _adminCommentCtrl.dispose();
    _pendingDescCtrl.dispose();
    super.dispose();
  }

  // ── API ────────────────────────────────────────────────────────────────────
  bool _initialLoadDone = false;

  Future<void> _loadDetail() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _errorMessage = '';
      _isEditingApproved = false;
      if (_initialLoadDone) _activeKraIndex = 0;
      _decisions.clear();
      _selectedScores.clear();
    });
    try {
      final response = await _apiService.callApi(
        requestTag: 'get_employee_task_details',
        vcon: {
          'id': widget.taskId,
          'completion_date': widget.completionDate,
          'type': widget.taskType,
          if (widget.timezoneId != null) 'timezone_id': widget.timezoneId,
          if (widget.taskTimeId != null && widget.taskTimeId!.isNotEmpty)
            'task_time_id': widget.taskTimeId,
        },
        requireAuth: true,
      );
      if (!mounted) return;
      final content = response['content'] as Map<String, dynamic>? ?? {};
      setState(() {
        _data = Map<String, dynamic>.from(content['data'] ?? {});

        String approvedAtValue = '';

        if (_todayStatus['approved_at'] != null) {
          approvedAtValue = _todayStatus['approved_at'].toString();
        } else if (_todayStatus['approval_timestamps']?['originally_approved_at'] !=
            null) {
          approvedAtValue =
              _todayStatus['approval_timestamps']['originally_approved_at']
                  .toString();
        } else if (_todayStatus['last_updated'] != null) {
          approvedAtValue = _todayStatus['last_updated'].toString();
        } else if (_todayStatus['approval_date'] != null) {
          approvedAtValue = _todayStatus['approval_date'].toString();
        } else if (_todayStatus['last_approved_at'] != null) {
          approvedAtValue = _todayStatus['last_approved_at'].toString();
        } else {
          String fallback = '';
          _todayStatus.forEach((key, value) {
            if (fallback.isEmpty &&
                value is String &&
                RegExp(r'\d{4}-\d{2}-\d{2}').hasMatch(value)) {
              fallback = value;
            }
          });
          approvedAtValue = fallback;
        }

        _originalApprovedAt = approvedAtValue;
        _isLoading = false;
        _initialLoadDone = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
        _initialLoadDone = true;
      });
    }
  }

  // ── Decision helpers ───────────────────────────────────────────────────────
  void _setDecision(String kraId, String kpiId, Map<String, dynamic> dec) {
    setState(() {
      _decisions[kraId] ??= {};
      _decisions[kraId]![kpiId] = dec;
    });
  }

  Map<String, dynamic>? _getDecision(String kraId, String kpiId) =>
      _decisions[kraId]?[kpiId];

  void _setSelectedScore(String kraId, String kpiId, Map<String, dynamic> sel) {
    setState(() {
      _selectedScores[kraId] ??= {};
      _selectedScores[kraId]![kpiId] = sel;
    });
  }

  Map<String, dynamic>? _getSelectedScore(String kraId, String kpiId) =>
      _selectedScores[kraId]?[kpiId];

  bool get _hasAnyDecision => _decisions.values.any((m) => m.isNotEmpty);

  // ── Score extraction ───────────────────────────────────────────────────────
  Map<String, dynamic> _getScoresForKRA(int kraId) {
    final submitted =
        _todayStatus['submitted_scores'] as Map<String, dynamic>? ?? {};
    final selfReported = List<Map<String, dynamic>>.from(
      submitted['self_reported'] ?? [],
    );
    final approved = List<Map<String, dynamic>>.from(
      submitted['approved'] ?? [],
    );

    final selfMap = <String, dynamic>{};
    final approvedMap = <String, dynamic>{};

    for (final kraData in approved) {
      if (_matchesKraId(kraData['kra_id'], kraId)) {
        for (final kpi in List<Map<String, dynamic>>.from(
          kraData['kpi_indicators'] ?? [],
        )) {
          approvedMap[kpi['kpi_id'].toString()] = {
            'score': kpi['approved_score'] ?? kpi['score'],
            'approved_score': kpi['approved_score'] ?? kpi['score'],
            'original_score': kpi['original_score'],
            'approval_status': kpi['approval_status'],
            'score_label_id': kpi['score_label_id'],
          };
        }
        break;
      }
    }

    for (final kraData in selfReported) {
      if (_matchesKraId(kraData['kra_id'], kraId)) {
        for (final kpi in List<Map<String, dynamic>>.from(
          kraData['kpi_indicators'] ?? [],
        )) {
          selfMap[kpi['kpi_id'].toString()] = {
            'score': kpi['selected_score'],
            'score_label_id': kpi['score_label_id'],
          };
        }
        break;
      }
    }

    if (selfMap.isEmpty && approvedMap.isNotEmpty) {
      approvedMap.forEach((kpiId, data) {
        final originalScore = data['original_score'];
        final approvedScore = data['approved_score'];
        if (originalScore != null && originalScore != approvedScore) {
          selfMap[kpiId] = {
            'score': originalScore,
            'score_label_id': data['score_label_id'],
          };
        }
      });
    }

    return {'self': selfMap, 'approved': approvedMap};
  }

  bool _matchesKraId(dynamic raw, int kraId) {
    if (raw is int) return raw == kraId;
    if (raw is num) return raw.toInt() == kraId;
    if (raw is String) return int.tryParse(raw) == kraId;
    return false;
  }

  // ── Submit SOP approval (initial or edit) ────────────────────────────────────
  Future<void> _submitApproval() async {
    final taskTimeId = _taskTimeId;
    if (taskTimeId.isEmpty) return;

    final List<Map<String, dynamic>> kraDetails = [];

    for (final kra in _kras) {
      final kraId = kra['kra_id']?.toString() ?? '';
      final kpis = List<Map<String, dynamic>>.from(kra['kpis'] ?? []);
      final List<Map<String, dynamic>> kpiIndicators = [];

      final scores = _getScoresForKRA(int.tryParse(kraId) ?? 0);

      for (final kpi in kpis) {
        final kpiId = kpi['kpi_id']?.toString() ?? '';
        final decision = _getDecision(kraId, kpiId);
        final sel = _getSelectedScore(kraId, kpiId);

        if (decision != null) {
          final ind = <String, dynamic>{
            'kpi_id': kpi['kpi_id'],
            'selected_score': decision['selected_score'] ?? 0,
            'approval_decision': decision['decision'],
          };
          if (decision['score_id'] != null)
            ind['score_id'] = decision['score_id'];
          kpiIndicators.add(ind);
        } else if (sel != null) {
          kpiIndicators.add({
            'kpi_id': kpi['kpi_id'],
            'selected_score': sel['selected_score'] ?? 0,
            'approval_decision': 'approved',
            'score_id': sel['score_id'],
          });
        } else {
          final approvedKpi =
          scores['approved']?[kpiId] as Map<String, dynamic>?;
          final selfKpi = scores['self']?[kpiId] as Map<String, dynamic>?;
          final bool kpiAlreadyApproved =
              approvedKpi?['approval_status'] == 'approved';
          if (kpiAlreadyApproved && approvedKpi != null) {
            kpiIndicators.add({
              'kpi_id': kpi['kpi_id'],
              'selected_score': approvedKpi['score'] ?? 0,
              'approval_decision': 'approved',
              'score_id': approvedKpi['score_label_id'],
            });
          } else {
            kpiIndicators.add({
              'kpi_id': kpi['kpi_id'],
              'selected_score': selfKpi?['score'] ?? 0,
              'approval_decision': 'approved',
              'score_id': selfKpi?['score_label_id'],
            });
          }
        }
      }
      if (kpiIndicators.isNotEmpty) {
        kraDetails.add({
          'kra_id': kra['kra_id'],
          'kpi_indicators': kpiIndicators,
        });
      }
    }

    setState(() => _isSubmitting = true);
    try {
      final response = await _apiService.callApi(
        requestTag: 'add_task_report',
        vcon: {
          'is_approval': true,
          'task_time_id': taskTimeId,
          'kra_details': kraDetails,
        },
        requireAuth: true,
      );
      if (!mounted) return;

      final content = response['content'] as Map<String, dynamic>?;
      final isEdit = content?['data']?['approval_edited'] == true;

      _showSnack(
        isEdit
            ? '✅ Approval updated successfully!'
            : '✅ Task approved successfully!',
        isError: false,
      );
      setState(() => _activeKraIndex = 0);
      await _loadDetail();
    } catch (e) {
      if (!mounted) return;
      _showSnack(
        'Error: ${e.toString().replaceFirst('Exception: ', '')}',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  // ── Submit Non-SOP approval ────────────────────────────────────────────────
  Future<void> _submitNonSopApproval() async {
    final taskTimeId = _taskTimeId;
    final scoreText = _nonSopScoreCtrl.text.trim();
    if (taskTimeId.isEmpty || scoreText.isEmpty) return;
    final score = double.tryParse(scoreText);
    if (score == null || score < 0 || score > 100) {
      _showSnack('Enter a valid score between 0 and 100', isError: true);
      return;
    }

    setState(() => _isSubmittingNonSop = true);
    try {
      await _apiService.callApi(
        requestTag: 'add_task_report',
        vcon: {
          'is_approval': true,
          'task_time_id': taskTimeId,
          'completion_percentage': score,
        },
        requireAuth: true,
      );
      if (!mounted) return;
      _showSnack('✅ Score submitted!', isError: false);
      _nonSopScoreCtrl.clear();
      await _loadDetail();
    } catch (e) {
      if (!mounted) return;
      _showSnack(
        'Error: ${e.toString().replaceFirst('Exception: ', '')}',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isSubmittingNonSop = false);
    }
  }

  // ── Submit Admin Comment ───────────────────────────────────────────────────
  Future<void> _submitAdminComment() async {
    final taskTimeId = _taskTimeId;
    final comment = _adminCommentCtrl.text.trim();
    if (taskTimeId.isEmpty || comment.isEmpty) {
      _showSnack('Please enter a comment', isError: true);
      return;
    }

    setState(() => _isSubmittingComment = true);
    try {
      await _apiService.callApi(
        requestTag: 'add_admin_description',
        vcon: {'task_time_id': taskTimeId, 'admin_description': comment},
        requireAuth: true,
      );
      if (!mounted) return;
      _showSnack('✅ Admin comment saved!', isError: false);
      _adminCommentCtrl.clear();
      await _loadDetail();
    } catch (e) {
      if (!mounted) return;
      _showSnack(
        'Error: ${e.toString().replaceFirst('Exception: ', '')}',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isSubmittingComment = false);
    }
  }

  // ── Submit Pending / Incomplete Task Update ───────────────────────────────
  Future<void> _submitPendingTaskUpdate() async {
    final desc = _pendingDescCtrl.text.trim();

    final List<Map<String, dynamic>> kraDetails = [];

    for (final kra in _kras) {
      final kraId = kra['kra_id']?.toString() ?? '';
      final kpis = List<Map<String, dynamic>>.from(kra['kpis'] ?? []);
      final List<Map<String, dynamic>> kpiIndicators = [];
      final scores = _getScoresForKRA(int.tryParse(kraId) ?? 0);

      for (final kpi in kpis) {
        final kpiId = kpi['kpi_id']?.toString() ?? '';
        final decision = _getDecision(kraId, kpiId);
        final sel = _getSelectedScore(kraId, kpiId);

        if (decision != null) {
          final ind = <String, dynamic>{
            'kpi_id': kpi['kpi_id'],
            'selected_score': decision['selected_score'] ?? 0,
            'approval_decision': decision['decision'],
          };
          if (decision['score_id'] != null)
            ind['score_id'] = decision['score_id'];
          kpiIndicators.add(ind);
        } else if (sel != null) {
          kpiIndicators.add({
            'kpi_id': kpi['kpi_id'],
            'selected_score': sel['selected_score'] ?? 0,
            'approval_decision': 'approved',
            'score_id': sel['score_id'],
          });
        } else {
          final approvedKpi =
          scores['approved']?[kpiId] as Map<String, dynamic>?;
          final selfKpi = scores['self']?[kpiId] as Map<String, dynamic>?;
          final alreadyApproved = approvedKpi?['approval_status'] == 'approved';
          if (alreadyApproved && approvedKpi != null) {
            kpiIndicators.add({
              'kpi_id': kpi['kpi_id'],
              'selected_score': approvedKpi['score'] ?? 0,
              'approval_decision': 'approved',
              'score_id': approvedKpi['score_label_id'],
            });
          } else {
            kpiIndicators.add({
              'kpi_id': kpi['kpi_id'],
              'selected_score': selfKpi?['score'] ?? 0,
              'approval_decision': 'approved',
              'score_id': selfKpi?['score_label_id'],
            });
          }
        }
      }

      if (kpiIndicators.isNotEmpty) {
        kraDetails.add({
          'kra_id': kra['kra_id'],
          'kpi_indicators': kpiIndicators,
        });
      }
    }

    final hasKraSelections = kraDetails.isNotEmpty;

    if (desc.isEmpty && !hasKraSelections) {
      _showSnack(
        'Select KPI scores or enter a description to update',
        isError: true,
      );
      return;
    }

    final vcon = <String, dynamic>{
      'sop_id': widget.taskId,
      'task_date': widget.completionDate,
    };

    final snapshotId =
        _todayStatus['snapshot_id'] ??
            _todayStatus['history_id'] ??
            _todayStatus['timezone_id'];
    if (snapshotId != null) vcon['id'] = snapshotId;

    if (desc.isNotEmpty) vcon['description'] = desc;
    if (hasKraSelections) vcon['kra_details'] = kraDetails;

    setState(() => _isSubmittingPendingUpdate = true);
    try {
      await _apiService.callApi(
        requestTag: 'update_incomplete_task',
        vcon: vcon,
        requireAuth: true,
      );
      if (!mounted) return;
      _showSnack('✅ Task updated successfully!', isError: false);
      _pendingDescCtrl.clear();
      _decisions.clear();
      _selectedScores.clear();
      await _loadDetail();
    } catch (e) {
      if (!mounted) return;
      _showSnack(
        'Error: ${e.toString().replaceFirst('Exception: ', '')}',
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _isSubmittingPendingUpdate = false);
    }
  }

  void _showSnack(String msg, {required bool isError}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontSize: _fontSizeBase)),
        backgroundColor: isError ? _danger : _success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  double _parsePercentage(dynamic v) {
    if (v == null) return 0;
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.replaceAll('%', '').trim()) ?? 0;
    return 0;
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // BUILD
  // ═══════════════════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _surface,
      appBar: _buildAppBar(),
      body:
      _isLoading
          ? _buildLoading()
          : _errorMessage.isNotEmpty
          ? _buildError()
          : _buildBody(),
      floatingActionButton:
      (!_isLoading &&
          _errorMessage.isEmpty &&
          _data.isNotEmpty &&
          _todayStatus['is_completed'] == true)
          ? _buildMessageFAB()
          : null,
    );
  }

  AppBar _buildAppBar() {
    final weightage = _data['total_weightage'];
    final showEditBadge =
        _isApproved && _canEditApproved && !_isEditingApproved;

    return AppBar(
      backgroundColor: _white,
      foregroundColor: _ink,
      elevation: 0,
      centerTitle: false,
      leadingWidth: 44,
      titleSpacing: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded, size: 24),
        onPressed: () => Navigator.pop(context),
        padding: const EdgeInsets.only(left: 8),
      ),
      title:
      _isLoading
          ? const Text(
        'Task Detail',
        style: TextStyle(
          fontSize: _fontSizeLarge,
          fontWeight: FontWeight.w700,
        ),
      )
          : Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _data['task_name'] ?? 'Task Detail',
                  style: const TextStyle(
                    fontSize: _fontSizeMedium,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${_data['employee_name'] ?? ''} • ${_data['department'] ?? ''}',
                  style: const TextStyle(
                    fontSize: _fontSizeSmall,
                    color: _inkLight,
                  ),
                ),
              ],
            ),
          ),
          if (weightage != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                color: _primary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _primary.withOpacity(0.25)),
              ),
              child: Text(
                'W: $weightage%',
                style: const TextStyle(
                  fontSize: _fontSizeSmall,
                  fontWeight: FontWeight.w800,
                  color: _primary,
                ),
              ),
            ),
          ],
          const SizedBox(width: 8),
          if (_isEditingApproved)
            GestureDetector(
              onTap: () {
                setState(() => _isEditingApproved = false);
                _decisions.clear();
                _selectedScores.clear();
                _showSnack('Edit mode cancelled', isError: false);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: _danger.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _danger.withOpacity(0.35)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Icon(Icons.close_rounded, size: 13, color: _danger),
                    SizedBox(width: 5),
                    Text(
                      'Cancel Edit',
                      style: TextStyle(
                        fontSize: _fontSizeSmall,
                        fontWeight: FontWeight.w800,
                        color: _danger,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            _buildStatusChip(),
          if (showEditBadge) ...[
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () {
                setState(() => _isEditingApproved = true);
                _showSnack(
                  'Edit mode enabled - you can modify approved scores',
                  isError: false,
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: _warning.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _warning.withOpacity(0.35)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Icon(Icons.edit_rounded, size: 13, color: _warning),
                    SizedBox(width: 5),
                    Text(
                      'Edit',
                      style: TextStyle(
                        fontSize: _fontSizeSmall,
                        fontWeight: FontWeight.w800,
                        color: _warning,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1),
        child: Container(height: 1, color: _border),
      ),
      actions: [
        if (!_isLoading && _errorMessage.isEmpty && _data.isNotEmpty)
          IconButton(
            icon: const Icon(Icons.info_outline_rounded, size: 22),
            tooltip: 'Task Info',
            onPressed: _showInfoDialog,
          ),
      ],
    );
  }

  // ── Info sheet (mirrors the avatar-tap sheet on the task list screen) ──────
  void _showInfoDialog() {
    HapticFeedback.lightImpact();
    final schedule = _data['schedule'] as Map<String, dynamic>? ?? {};
    final actual = _data['actual_time'] as Map<String, dynamic>? ?? {};
    final overrunStatus = _data['overrun_status'] as Map<String, dynamic>? ?? {};
    final overlapStatus = _data['overlap_status'] as Map<String, dynamic>? ?? {};
    final rawDesc =
        _todayStatus['tz_description']?.toString().trim() ??
            _data['description']?.toString().trim() ??
            '';

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder:
          (_) => TaskInfoSheet(
        taskName: _data['task_name']?.toString() ?? '',
        description: rawDesc,
        objective: _data['objective']?.toString().trim() ?? '',
        isSop: _isSop,
        accentColor: _isSop ? _accent : _orange,
        scheduledStart: schedule['scheduled_start']?.toString() ?? '',
        scheduledEnd: schedule['scheduled_end']?.toString() ?? '',
        actualStarts: List<String>.from(
          (actual['start_times'] as List<dynamic>? ?? []).map(
                (e) => e.toString(),
          ),
        ),
        actualEnds: List<String>.from(
          (actual['end_times'] as List<dynamic>? ?? []).map(
                (e) => e.toString(),
          ),
        ),
        totalHours: actual['total_hours']?.toString() ?? '',
        isCompleted: _todayStatus['is_completed'] == true,
        isApproved: _isApproved,
        selfScoreRaw: _todayStatus['completion_percentage']?.toString() ?? '0%',
        approvedScoreRaw: _todayStatus['approved_percentage']?.toString(),
        taskStatus: _taskStatus,
        department: _data['department']?.toString() ?? '',
        designation: _data['designation']?.toString() ?? '',
        lineName: _data['line_name']?.toString() ?? '',
        frequencyType: _data['frequency_type']?.toString() ?? '',
        totalWeightage: _data['total_weightage'],
        isScheduledOverlap: overlapStatus['scheduled_overlap'] == true,
        isActualOverlap: overlapStatus['actual_overlap'] == true,
        isOverrun: overrunStatus['overrun_into_next'] == true,
        overrunMinutes: (overrunStatus['overrun_minutes'] as num?)?.toInt() ?? 0,
        overrunAffects: List<dynamic>.from(overrunStatus['overrun_affects'] ?? []),
        kras: _kras,
        adminComment: _snapshotDescription,
        snapshotApprovedPct: _snapshotApprovedPct,
      ),
    );
  }

  // ── Status chip for AppBar ─────────────────────────────────────────────────
  Widget _buildStatusChip() {
    if (!_isSop) {
      if (_isApproved) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: _success.withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _success.withOpacity(0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(Icons.verified_rounded, size: 13, color: _success),
              SizedBox(width: 5),
              Text(
                'Approved',
                style: TextStyle(
                  fontSize: _fontSizeSmall,
                  fontWeight: FontWeight.w800,
                  color: _success,
                ),
              ),
            ],
          ),
        );
      }
      if (_isPendingApproval) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: _warning.withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: _warning.withOpacity(0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(Icons.pending_actions_rounded, size: 13, color: _warning),
              SizedBox(width: 5),
              Text(
                'Pending',
                style: TextStyle(
                  fontSize: _fontSizeSmall,
                  fontWeight: FontWeight.w800,
                  color: _warning,
                ),
              ),
            ],
          ),
        );
      }
      return const SizedBox.shrink();
    }

    final status = _taskStatus;
    Color color;
    IconData icon;
    String label;

    switch (status) {
      case 'submitted_pending_approval':
        color = _warning;
        icon = Icons.pending_actions_rounded;
        label = 'Pending';
        break;
      case 'approved':
        color = _success;
        icon = Icons.verified_rounded;
        label = 'Approved';
        break;
      case 'overdue':
        color = _danger;
        icon = Icons.warning_amber_rounded;
        label = 'Overdue';
        break;
      case 'draft_incomplete':
        color = _orange;
        icon = Icons.edit_note_rounded;
        label = 'Draft';
        break;
      case 'completed':
        color = _teal;
        icon = Icons.task_alt_rounded;
        label = 'Done';
        break;
      default:
        color = _inkLighter;
        icon = Icons.radio_button_unchecked_rounded;
        label = 'Not Started';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: _fontSizeSmall,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // ── Loading ────────────────────────────────────────────────────────────────
  Widget _buildLoading() => const Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        CircularProgressIndicator(color: _primary),
        SizedBox(height: 18),
        Text(
          'Loading task details…',
          style: TextStyle(color: _inkLight, fontSize: _fontSizeBase),
        ),
      ],
    ),
  );

  // ── Error ──────────────────────────────────────────────────────────────────
  Widget _buildError() => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _danger.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.error_outline_rounded,
              color: _danger,
              size: 40,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            _errorMessage,
            textAlign: TextAlign.center,
            style: const TextStyle(color: _inkLight, fontSize: _fontSizeBase),
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: _loadDetail,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text(
              'Retry',
              style: TextStyle(fontSize: _fontSizeBase),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _primary,
              foregroundColor: _white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
          ),
        ],
      ),
    ),
  );

  // ── Body ───────────────────────────────────────────────────────────────────
  Widget _buildBody() {
    return SingleChildScrollView(
      controller: _bodyScrollCtrl,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_isSop && _kras.isNotEmpty) ...[
            _buildKRASection(),
            if (!(_todayStatus['is_completed'] == true) && _isApproved) ...[
              if ((_snapshotDescription != null &&
                  _snapshotDescription!.isNotEmpty) ||
                  (_snapshotApprovedPct != null &&
                      _snapshotApprovedPct!.isNotEmpty)) ...[
                const SizedBox(height: 12),
                _buildInlineSnapshotCard(),
              ],
            ],
            const SizedBox(height: 14),
          ],

          if (_isDraftIncomplete || _isPendingNotApproved) ...[
            _buildPendingTaskUpdateCard(),
            const SizedBox(height: 14),
          ],

          if (!_isSop && (_isPendingApproval || _isEditingApproved)) ...[
            _buildNonSopApprovalCard(),
            const SizedBox(height: 14),
          ],

          if (!_isSop && !_isPendingApproval) _buildNonSopInfoCard(),

          if (_isApproved && !_isEditingApproved) ...[
            const SizedBox(height: 14),
            _buildApprovedBanner(),
          ],
        ],
      ),
    );
  }

  // ── Task Info Bottom Sheet ─────────────────────────────────────────────────
  void _showTaskInfoSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => DraggableScrollableSheet(
        initialChildSize: 0.75,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        expand: false,
        builder:
            (_, scrollCtrl) => Container(
          decoration: const BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(24),
            ),
          ),
          child: Column(
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 10),
                  width: 42,
                  height: 5,
                  decoration: BoxDecoration(
                    color: _border,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 14),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: _primary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: _primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'Task Details',
                      style: TextStyle(
                        fontSize: _fontSizeMedium,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ],
                ),
              ),
              Container(height: 1, color: _border),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  children: [
                    _buildHeaderCard(),
                    if ((_snapshotDescription != null &&
                        _snapshotDescription!.isNotEmpty) ||
                        (_snapshotApprovedPct != null &&
                            _snapshotApprovedPct!.isNotEmpty)) ...[
                      const SizedBox(height: 14),
                      _buildAdminCommentCard(),
                    ],
                    const SizedBox(height: 14),
                    _buildTimeCard(),
                    const SizedBox(height: 14),
                    if (_data['overlap_status']?['is_overlapped'] ==
                        true ||
                        _data['overlap_status']?['scheduled_overlap'] ==
                            true ||
                        _data['overlap_status']?['actual_overlap'] ==
                            true) ...[
                      _buildOverlapCard(),
                      const SizedBox(height: 14),
                    ],
                    if (_data['overrun_status']?['overrun_into_next'] ==
                        true) ...[
                      _buildOverrunCard(),
                      const SizedBox(height: 14),
                    ],
                    _buildDescriptionCard(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // HEADER CARD
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildHeaderCard() {
    final status = _taskStatus;
    final completionPct = _parsePercentage(
      _todayStatus['completion_percentage'],
    );
    final approvedPct = _parsePercentage(_todayStatus['approved_percentage']);
    final weightage = _data['total_weightage'] ?? 0;
    final type = _data['type'] ?? '';
    final designation = _data['designation']?.toString().trim() ?? '';

    Color statusColor;
    String statusLabel;
    IconData statusIcon;

    if (_isApproved) {
      statusColor = _success;
      statusLabel = 'Approved';
      statusIcon = Icons.verified_rounded;
    } else if (_isPendingApproval) {
      statusColor = _warning;
      statusLabel = 'Pending Approval';
      statusIcon = Icons.pending_actions_rounded;
    } else {
      switch (status) {
        case 'submitted_pending_approval':
          statusColor = _warning;
          statusLabel = 'Pending Approval';
          statusIcon = Icons.pending_actions_rounded;
          break;
        case 'approved':
          statusColor = _success;
          statusLabel = 'Approved';
          statusIcon = Icons.verified_rounded;
          break;
        case 'overdue':
          statusColor = _danger;
          statusLabel = 'Overdue';
          statusIcon = Icons.warning_amber_rounded;
          break;
        case 'draft_incomplete':
          statusColor = _orange;
          statusLabel = 'Draft';
          statusIcon = Icons.edit_note_rounded;
          break;
        default:
          statusColor = _inkLighter;
          statusLabel = 'Not Started';
          statusIcon = Icons.radio_button_unchecked_rounded;
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border(left: BorderSide(color: statusColor, width: 5)),
        boxShadow: [
          BoxShadow(
            color: statusColor.withOpacity(0.10),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: (type == 'sop' ? _accent : _orange).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    type.toUpperCase(),
                    style: TextStyle(
                      fontSize: _fontSizeSmall,
                      fontWeight: FontWeight.w800,
                      color: type == 'sop' ? _accent : _orange,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: statusColor.withOpacity(0.35)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(statusIcon, size: 13, color: statusColor),
                      const SizedBox(width: 5),
                      Text(
                        statusLabel,
                        style: TextStyle(
                          fontSize: _fontSizeSmall,
                          fontWeight: FontWeight.w800,
                          color: statusColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _data['task_name'] ?? '',
              style: const TextStyle(
                fontSize: _fontSizeLarge,
                fontWeight: FontWeight.w800,
                color: _ink,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              [
                _data['department'],
                if (designation.isNotEmpty) designation,
              ].where((e) => e != null && e.toString().isNotEmpty).join(' • '),
              style: const TextStyle(fontSize: _fontSizeBase, color: _inkLight),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                _infoChip(
                  Icons.bar_chart_rounded,
                  'Weight: $weightage%',
                  _primary,
                ),
                const SizedBox(width: 10),
                _infoChip(
                  Icons.repeat_rounded,
                  (_data['frequency']?['type'] ?? 'daily')
                      .toString()
                      .capitalize(),
                  _teal,
                ),
                if (_data['action_required'] != null) ...[
                  const SizedBox(width: 10),
                  _infoChip(
                    Icons.flag_rounded,
                    _data['action_required']
                        .toString()
                        .replaceAll('_', ' ')
                        .capitalize(),
                    _warning,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            _buildProgressRow(
              'Reported',
              completionPct,
              _todayStatus['completion_percentage']?.toString() ?? '0%',
              _primary,
            ),
            const SizedBox(height: 10),
            _buildProgressRow(
              'Approved',
              approvedPct,
              _todayStatus['approved_percentage']?.toString() ?? '0%',
              _success,
            ),
          ],
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // TIME CARD
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildTimeCard() {
    final schedule = _data['schedule'] as Map<String, dynamic>? ?? {};
    final actual = _data['actual_time'] as Map<String, dynamic>? ?? {};
    final starts = List.from(actual['start_times'] ?? []);
    final ends = List.from(actual['end_times'] ?? []);
    final totalHours = actual['total_hours']?.toString() ?? '';
    final buffer = schedule['buffer_time'];

    return _sectionCard(
      icon: Icons.access_time_filled_rounded,
      title: 'Time Details',
      color: _accent,
      child: Column(
        children: [
          if (_isSop) ...[
            _timeRow(
              icon: Icons.schedule_outlined,
              label: 'Scheduled',
              value:
              '${schedule['scheduled_start'] ?? '--'}  →  ${schedule['scheduled_end'] ?? '--'}',
              color: _accent,
            ),
          ],
          if (_isSop && buffer != null) ...[
            const SizedBox(height: 8),
            _timeRow(
              icon: Icons.hourglass_bottom_rounded,
              label: 'Buffer',
              value: '${buffer} min',
              color: _inkLight,
            ),
          ],
          if (starts.isNotEmpty) ...[
            const Divider(height: 18, color: Color(0xFFECEFF6)),
            ...List.generate(starts.length, (i) {
              final s = starts[i].toString();
              final e = i < ends.length ? ends[i].toString() : '--';
              return Padding(
                padding: EdgeInsets.only(bottom: i < starts.length - 1 ? 8 : 0),
                child: _timeRow(
                  icon: Icons.play_circle_outline_rounded,
                  label: 'Actual ${starts.length > 1 ? '#${i + 1}' : ''}',
                  value: '$s  →  $e',
                  color: const Color(0xFF0EA5E9),
                ),
              );
            }),
          ],
          if (totalHours.isNotEmpty) ...[
            const SizedBox(height: 8),
            _timeRow(
              icon: Icons.timer_rounded,
              label: 'Total Duration',
              value: totalHours,
              color: _orange,
              bold: true,
            ),
          ],
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // OVERLAP CARD
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildOverlapCard() {
    final overlaps = List<Map<String, dynamic>>.from(
      _data['overlap_status']?['overlaps'] ?? [],
    );
    final scheduledOverlap =
        _data['overlap_status']?['scheduled_overlap'] == true;
    final actualOverlap = _data['overlap_status']?['actual_overlap'] == true;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          colors: [const Color(0xFFF59E0B), const Color(0xFFEA580C)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFF59E0B).withOpacity(0.45),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.22),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(
                    Icons.call_merge_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    overlaps.isNotEmpty
                        ? '${overlaps.length} Time Overlap${overlaps.length > 1 ? 's' : ''} Detected'
                        : 'Time Overlap Detected',
                    style: const TextStyle(
                      fontSize: _fontSizeBase,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.22),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: const Icon(
                    Icons.warning_amber_rounded,
                    color: Colors.white,
                    size: 15,
                  ),
                ),
              ],
            ),
          ),
          if (scheduledOverlap || actualOverlap) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (scheduledOverlap)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.22),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.4),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(
                            Icons.calendar_today_rounded,
                            size: 12,
                            color: Colors.white,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Scheduled Overlap',
                            style: TextStyle(
                              fontSize: _fontSizeSmall,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (actualOverlap)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.22),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.4),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(
                            Icons.call_merge_rounded,
                            size: 12,
                            color: Colors.white,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Actual Overlap',
                            style: TextStyle(
                              fontSize: _fontSizeSmall,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (overlaps.isNotEmpty)
            Container(height: 1, color: Colors.white.withOpacity(0.18)),
          if (overlaps.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              child: Column(
                children:
                overlaps
                    .map(
                      (ov) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.92),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withOpacity(0.6),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFFF59E0B,
                            ).withOpacity(0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.access_time_rounded,
                            size: 13,
                            color: Color(0xFFF59E0B),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment:
                            CrossAxisAlignment.start,
                            children: [
                              Text(
                                ov['with_task_name'] ?? '',
                                style: const TextStyle(
                                  fontSize: _fontSizeBase,
                                  fontWeight: FontWeight.w700,
                                  color: _ink,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '${ov['overlap_start']} – ${ov['overlap_end']}  (${ov['overlap_duration_minutes']} min)',
                                style: const TextStyle(
                                  fontSize: _fontSizeSmall,
                                  color: _inkLight,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                )
                    .toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // OVERRUN CARD
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildOverrunCard() {
    final overrunMins =
        (_data['overrun_status']?['overrun_minutes'] as num?)?.toInt() ?? 0;
    final overrunAffects = List<Map<String, dynamic>>.from(
      _data['overrun_status']?['overrun_affects'] ?? [],
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _danger.withOpacity(0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _danger.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.timer_off_rounded, color: _danger, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Schedule Overrun  +${overrunMins} min',
                  style: const TextStyle(
                    fontSize: _fontSizeBase,
                    fontWeight: FontWeight.w700,
                    color: _danger,
                  ),
                ),
              ),
            ],
          ),
          if (overrunAffects.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  width: 4,
                  height: 14,
                  decoration: BoxDecoration(
                    color: _danger,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Affected Tasks',
                  style: TextStyle(
                    fontSize: _fontSizeSmall,
                    fontWeight: FontWeight.w700,
                    color: _danger,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ...overrunAffects.map((item) {
              final name = item['task_name']?.toString() ?? '';
              final start = item['scheduled_start']?.toString() ?? '';
              final end = item['scheduled_end']?.toString() ?? '';
              final impact = item['impact_minutes'];
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _danger.withOpacity(0.18)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.arrow_right_rounded,
                      size: 18,
                      color: _danger,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: const TextStyle(
                              fontSize: _fontSizeBase,
                              fontWeight: FontWeight.w700,
                              color: _ink,
                            ),
                          ),
                          if (start.isNotEmpty && end.isNotEmpty)
                            Text(
                              '$start – $end',
                              style: const TextStyle(
                                fontSize: _fontSizeSmall,
                                color: _inkLight,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (impact != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _danger.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '+${impact}m',
                          style: const TextStyle(
                            fontSize: _fontSizeSmall,
                            fontWeight: FontWeight.w700,
                            color: _danger,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // DESCRIPTION CARD
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildDescriptionCard() {
    final rawDesc =
        _todayStatus['tz_description']?.toString().trim() ??
            _data['description']?.toString().trim() ??
            '';
    final objective = _data['objective']?.toString().trim() ?? '';

    List<Map<String, dynamic>>? descMessages;
    String plainDesc = rawDesc;
    if (rawDesc.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawDesc);
        if (decoded is List) {
          descMessages =
              decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          plainDesc = '';
        }
      } catch (_) {}
    }

    return _sectionCard(
      icon: Icons.description_outlined,
      title: 'Task Info',
      color: _primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (objective.isNotEmpty) ...[
            _label('Objective', _orange),
            const SizedBox(height: 6),
            Text(
              objective,
              style: const TextStyle(
                fontSize: _fontSizeBase,
                color: _ink,
                height: 1.6,
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (descMessages != null && descMessages.isNotEmpty) ...[
            _label('Description', _primary),
            const SizedBox(height: 10),
            ...descMessages.map((msg) => _buildDescMessageBubble(msg)),
          ] else if (plainDesc.isNotEmpty) ...[
            _label('Description', _primary),
            const SizedBox(height: 6),
            Text(
              plainDesc,
              style: const TextStyle(
                fontSize: _fontSizeBase,
                color: _inkLight,
                height: 1.65,
              ),
            ),
          ],
          if (rawDesc.isEmpty && objective.isEmpty)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  'No description provided.',
                  style: TextStyle(color: _inkLighter, fontSize: _fontSizeBase),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDescMessageBubble(Map<String, dynamic> msg) {
    final userText = msg['user']?.toString().trim() ?? '';
    final adminText = msg['admin']?.toString().trim() ?? '';
    final addedBy = msg['added_by']?.toString().trim() ?? '';
    final timestamp = msg['timestamp']?.toString().trim() ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (userText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: _primary.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: const Icon(
                          Icons.person_rounded,
                          size: 12,
                          color: _primary,
                        ),
                      ),
                      const SizedBox(width: 7),
                      const Text(
                        'User',
                        style: TextStyle(
                          fontSize: _fontSizeSmall,
                          fontWeight: FontWeight.w700,
                          color: _primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    userText,
                    style: const TextStyle(
                      fontSize: _fontSizeBase,
                      color: _ink,
                      height: 1.55,
                    ),
                  ),
                ],
              ),
            ),
          if (userText.isNotEmpty && adminText.isNotEmpty)
            Container(
              margin: const EdgeInsets.symmetric(vertical: 10),
              height: 1,
              color: _border,
            ),
          if (adminText.isNotEmpty)
            Padding(
              padding: EdgeInsets.fromLTRB(
                12,
                userText.isEmpty ? 12 : 0,
                12,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: _success.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: const Icon(
                          Icons.admin_panel_settings_rounded,
                          size: 12,
                          color: _success,
                        ),
                      ),
                      const SizedBox(width: 7),
                      const Text(
                        'Admin',
                        style: TextStyle(
                          fontSize: _fontSizeSmall,
                          fontWeight: FontWeight.w700,
                          color: _success,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    adminText,
                    style: const TextStyle(
                      fontSize: _fontSizeBase,
                      color: _ink,
                      height: 1.55,
                    ),
                  ),
                ],
              ),
            ),
          if (addedBy.isNotEmpty || timestamp.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Row(
                children: [
                  if (addedBy.isNotEmpty) ...[
                    const Icon(
                      Icons.edit_rounded,
                      size: 12,
                      color: _inkLighter,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      addedBy,
                      style: const TextStyle(
                        fontSize: _fontSizeSmall,
                        color: _inkLighter,
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (timestamp.isNotEmpty)
                    Text(
                      timestamp,
                      style: const TextStyle(
                        fontSize: _fontSizeSmall,
                        color: _inkLighter,
                      ),
                    ),
                ],
              ),
            )
          else
            const SizedBox(height: 12),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // KRA SECTION
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildKRASection() {
    if (_kras.isEmpty) return const SizedBox.shrink();

    final kra = _kras[_activeKraIndex.clamp(0, _kras.length - 1)];
    final kraId = kra['kra_id']?.toString() ?? '';
    final kraIdInt = int.tryParse(kraId) ?? 0;
    final scores = _getScoresForKRA(kraIdInt);
    final kpis = List<Map<String, dynamic>>.from(kra['kpis'] ?? []);

    final canEditApproved =
        _isApproved && _canEditApproved && _isEditingApproved;
    final showSubmitButton = _isPendingApproval || canEditApproved;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: _accent.withOpacity(0.1),
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Icon(Icons.work_outline, size: 15, color: _accent),
            ),
            const SizedBox(width: 10),
            const Text(
              'Key Result Areas',
              style: TextStyle(
                fontSize: _fontSizeBase,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            const Spacer(),
            Text(
              '${_kras.length} KRA${_kras.length > 1 ? 's' : ''}',
              style: const TextStyle(
                fontSize: _fontSizeSmall,
                color: _inkLight,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        if (_kras.length > 1)
          SizedBox(
            height: 42,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _kras.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final isActive = i == _activeKraIndex;
                return GestureDetector(
                  onTap: () {
                    setState(() => _activeKraIndex = i);
                    _bodyScrollCtrl.animateTo(
                      0,
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOut,
                    );
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: isActive ? _accent : _white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isActive ? _accent : _border,
                        width: 1.5,
                      ),
                      boxShadow:
                      isActive
                          ? [
                        BoxShadow(
                          color: _accent.withOpacity(0.22),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ]
                          : [],
                    ),
                    child: Text(
                      'KRA ${i + 1}',
                      style: TextStyle(
                        fontSize: _fontSizeSmall,
                        fontWeight: FontWeight.w700,
                        color: isActive ? _white : _inkLight,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        const SizedBox(height: 12),

        Container(
          decoration: BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _accent.withOpacity(0.25)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: _accent.withOpacity(0.06),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(18),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: _accent.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${_activeKraIndex + 1}',
                        style: const TextStyle(
                          fontSize: _fontSizeBase,
                          fontWeight: FontWeight.w800,
                          color: _accent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        kra['kra_name'] ?? '',
                        style: const TextStyle(
                          fontSize: _fontSizeBase,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: _orange.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        'W: ${kra['weightage'] ?? 0}%',
                        style: const TextStyle(
                          fontSize: _fontSizeSmall,
                          fontWeight: FontWeight.w700,
                          color: _orange,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.quiz_rounded,
                          size: 13,
                          color: _primary,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          '${kpis.length} KPI${kpis.length != 1 ? 's' : ''}',
                          style: const TextStyle(
                            fontSize: _fontSizeSmall,
                            fontWeight: FontWeight.w700,
                            color: _primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    ...kpis.asMap().entries.map((entry) {
                      return Padding(
                        padding: EdgeInsets.only(
                          bottom: entry.key < kpis.length - 1 ? 14 : 0,
                        ),
                        child: _buildKPICard(
                          kraId: kraId,
                          kpi: entry.value,
                          kpiIndex: entry.key,
                          totalKpis: kpis.length,
                          scores: scores,
                          canEditApproved: canEditApproved,
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ],
          ),
        ),

        if (_kras.length == 1 && showSubmitButton) ...[
          const SizedBox(height: 12),
          _buildSubmitApprovalButton(),
        ],

        if (_kras.length > 1) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              if (_activeKraIndex > 0)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      setState(() => _activeKraIndex--);
                      _bodyScrollCtrl.animateTo(
                        0,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOut,
                      );
                    },
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 14,
                    ),
                    label: const Text(
                      'Prev KRA',
                      style: TextStyle(fontSize: _fontSizeBase),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _accent,
                      side: BorderSide(color: _accent.withOpacity(0.4)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                )
              else
                const Spacer(),
              const SizedBox(width: 12),
              if (_activeKraIndex < _kras.length - 1)
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () {
                      setState(() => _activeKraIndex++);
                      _bodyScrollCtrl.animateTo(
                        0,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOut,
                      );
                    },
                    icon: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                    label: const Text(
                      'Next KRA',
                      style: TextStyle(fontSize: _fontSizeBase),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: _white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      elevation: 0,
                    ),
                  ),
                )
              else
                Expanded(
                  child:
                  showSubmitButton
                      ? _buildSubmitApprovalButton()
                      : Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 14,
                    ),
                    decoration: BoxDecoration(
                      color: _success.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _success.withOpacity(0.3),
                      ),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.check_circle_outline,
                          size: 16,
                          color: _success,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'All KRAs Reviewed',
                          style: TextStyle(
                            fontSize: _fontSizeBase,
                            fontWeight: FontWeight.w700,
                            color: _success,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // KPI CARD
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildKPICard({
    required String kraId,
    required Map<String, dynamic> kpi,
    required int kpiIndex,
    required int totalKpis,
    required Map<String, dynamic> scores,
    required bool canEditApproved,
  }) {
    final kpiId = kpi['kpi_id']?.toString() ?? '';
    final scoreLabels = List<Map<String, dynamic>>.from(
      kpi['score_labels'] ?? [],
    );
    final targetValue = kpi['target_value'] ?? 0;

    final selfScore = scores['self']?[kpiId] as Map<String, dynamic>?;
    final approvedScore = scores['approved']?[kpiId] as Map<String, dynamic>?;
    final selfLabelId = selfScore?['score_label_id'];
    final approvedLabelId = approvedScore?['score_label_id'];
    final approvalStatus = approvedScore?['approval_status'] as String?;

    final bool isApiApproved = approvalStatus == 'approved';
    final decision = _getDecision(kraId, kpiId);
    final decisionType = decision?['decision'] as String?;

    final bool isLocked =
        !canEditApproved && (isApiApproved || decisionType == 'approved');

    String? selfLabelText;
    for (final lbl in scoreLabels) {
      if (lbl['score_label_id'] == selfLabelId) {
        selfLabelText = lbl['label']?.toString();
        break;
      }
    }

    return Container(
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color:
          canEditApproved
              ? _warning.withOpacity(0.45)
              : (decisionType == 'approved'
              ? _success.withOpacity(0.45)
              : _border),
          width: canEditApproved ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: _primary.withOpacity(0.05),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: _primary.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: const Icon(
                    Icons.quiz_rounded,
                    color: _primary,
                    size: 14,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        kpi['kpi_name'] ?? 'KPI',
                        style: const TextStyle(
                          fontSize: _fontSizeBase,
                          fontWeight: FontWeight.w700,
                          color: _ink,
                          height: 1.4,
                        ),
                      ),
                      Text(
                        'KPI ${kpiIndex + 1} of $totalKpis',
                        style: const TextStyle(
                          fontSize: _fontSizeSmall,
                          color: _inkLighter,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _success.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    'Target: $targetValue',
                    style: const TextStyle(
                      fontSize: _fontSizeSmall,
                      fontWeight: FontWeight.w700,
                      color: _success,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (scoreLabels.isNotEmpty) ...[
                  Text(
                    canEditApproved ? 'Edit Score Labels' : 'Score Labels',
                    style: const TextStyle(
                      fontSize: _fontSizeSmall,
                      fontWeight: FontWeight.w700,
                      color: _inkLighter,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...scoreLabels.map(
                        (lbl) => _buildScoreLabelRow(
                      lbl: lbl,
                      kraId: kraId,
                      kpiId: kpiId,
                      selfLabelId: selfLabelId,
                      approvedLabelId: approvedLabelId,
                      approvedScoreValue:
                      approvedScore?['score'] ??
                          approvedScore?['approved_score'],
                      approvalStatus: approvalStatus,
                      decision: decision,
                      decisionType: decisionType,
                      selectedScore: _getSelectedScore(kraId, kpiId),
                      isLocked: isLocked,
                      canEditApproved: canEditApproved,
                    ),
                  ),
                ],
                if (!isLocked &&
                    (_isPendingApproval ||
                        canEditApproved ||
                        _isPendingNotApproved)) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: Builder(
                      builder: (context) {
                        final sel = _getSelectedScore(kraId, kpiId);
                        final hasSelection = sel != null;
                        return ElevatedButton.icon(
                          onPressed:
                          hasSelection
                              ? () {
                            final dynamic scoreId =
                                sel?['score_id'] ?? selfLabelId;
                            if (scoreId == null) return;

                            double scoreVal = 0.0;
                            if (sel != null &&
                                sel['selected_score'] != null) {
                              final v = sel['selected_score'];
                              scoreVal = v is num ? v.toDouble() : 0.0;
                            } else {
                              final match = scoreLabels.firstWhere(
                                    (l) =>
                                l['score_label_id'] == selfLabelId,
                                orElse: () => <String, dynamic>{},
                              );
                              final s = match['score'];
                              scoreVal = s is num ? s.toDouble() : 0.0;
                            }

                            final String lbl =
                                (sel?['label'] as String?) ??
                                    selfLabelText ??
                                    '';
                            final bool isOverride =
                                (sel?['is_override'] as bool?) ?? false;

                            _setDecision(kraId, kpiId, {
                              'decision': 'approved',
                              'score_id': scoreId,
                              'selected_score': scoreVal,
                              'label': lbl,
                              'is_override': isOverride,
                            });
                          }
                              : null,
                          icon: const Icon(
                            Icons.check_circle_outline_rounded,
                            size: 16,
                          ),
                          label: Text(
                            canEditApproved ? 'Update Score' : 'Approve',
                            style: const TextStyle(fontSize: _fontSizeBase),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: hasSelection ? _success : _border,
                            foregroundColor:
                            hasSelection ? _white : _inkLighter,
                            disabledBackgroundColor: _border,
                            disabledForegroundColor: _inkLighter,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            elevation: 0,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScoreLabelRow({
    required Map<String, dynamic> lbl,
    required String kraId,
    required String kpiId,
    required dynamic selfLabelId,
    required dynamic approvedLabelId,
    required dynamic approvedScoreValue,
    required String? approvalStatus,
    required Map<String, dynamic>? decision,
    required String? decisionType,
    required Map<String, dynamic>? selectedScore,
    required bool isLocked,
    required bool canEditApproved,
  }) {
    final lblId = lbl['score_label_id'];
    final lblText = lbl['label']?.toString() ?? '';
    final lblScore = lbl['score'];

    final isSelfSelected = selfLabelId != null && lblId == selfLabelId;
    final isApiTrulyApproved = approvalStatus == 'approved';

    final isPreviouslyApproved =
        isApiTrulyApproved &&
            ((approvedLabelId != null && lblId == approvedLabelId) ||
                (approvedLabelId == null &&
                    approvedScoreValue != null &&
                    lblScore is num &&
                    (approvedScoreValue as num) == lblScore));

    final isApprovedSelected = isPreviouslyApproved && !canEditApproved;

    final isAdminSelected =
        selectedScore?['score_id'] == lblId &&
            (canEditApproved || _isPendingApproval || _isPendingNotApproved);

    final isAdminOverride =
        decision?['score_id'] == lblId &&
            decisionType == 'approved' &&
            (canEditApproved || !isApiTrulyApproved || _isPendingNotApproved);

    final bool isEditOverride =
        isAdminSelected && !isSelfSelected && !isPreviouslyApproved;

    Color scoreColor;
    if (lblScore is num) {
      if (lblScore >= 70) {
        scoreColor = _success;
      } else if (lblScore >= 0) {
        scoreColor = _warning;
      } else {
        scoreColor = _danger;
      }
    } else {
      scoreColor = _inkLighter;
    }

    final bool isAdminOnEmployeeRow =
        (isAdminSelected || isAdminOverride) && isSelfSelected;
    final bool isAdminOnOtherRow =
        (isAdminSelected || isAdminOverride) && !isSelfSelected;
    final bool isHighlighted =
        isSelfSelected ||
            isApprovedSelected ||
            isPreviouslyApproved ||
            isAdminSelected ||
            isAdminOverride;

    Color bgColor;
    if (isAdminOnEmployeeRow || isAdminOnOtherRow || isAdminOverride) {
      bgColor = _accent.withOpacity(0.07);
    } else if (isApprovedSelected) {
      bgColor = _success.withOpacity(0.07);
    } else if (canEditApproved && isPreviouslyApproved) {
      bgColor = _success.withOpacity(0.04);
    } else if (isSelfSelected) {
      bgColor = _primary.withOpacity(0.08);
    } else {
      bgColor = _white;
    }

    Color borderColor;
    double borderWidth;
    if (isAdminOnEmployeeRow) {
      borderColor = _accent;
      borderWidth = 1.5;
    } else if (isAdminOnOtherRow || isEditOverride) {
      borderColor = _orange;
      borderWidth = 1.5;
    } else if (isAdminOverride && !isAdminSelected) {
      borderColor = _success;
      borderWidth = 1.5;
    } else if (isApprovedSelected) {
      borderColor = _success.withOpacity(0.5);
      borderWidth = 1.5;
    } else if (canEditApproved && isPreviouslyApproved) {
      borderColor = _success.withOpacity(0.35);
      borderWidth = 1.5;
    } else if (isSelfSelected) {
      borderColor = _primary.withOpacity(0.5);
      borderWidth = 1.5;
    } else {
      borderColor = _border;
      borderWidth = 1.0;
    }

    Widget rowContent = Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: borderWidth),
        boxShadow:
        (isAdminOnEmployeeRow || isAdminOnOtherRow || isAdminOverride)
            ? [
          BoxShadow(
            color: borderColor.withOpacity(0.30),
            blurRadius: 8,
            offset: const Offset(0, 2),
            spreadRadius: 1,
          ),
        ]
            : [],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              color: isHighlighted ? scoreColor : scoreColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(7),
            ),
            alignment: Alignment.center,
            child: Text(
              lblScore?.toString() ?? '--',
              style: TextStyle(
                fontSize: _fontSizeBase,
                fontWeight: FontWeight.w800,
                color: isHighlighted ? _white : scoreColor,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              lblText,
              style: TextStyle(
                fontSize: _fontSizeBase,
                color: isHighlighted ? _ink : _inkLight,
                fontWeight: isHighlighted ? FontWeight.w600 : FontWeight.w400,
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isSelfSelected)
                Tooltip(
                  message:
                  isAdminOnEmployeeRow
                      ? 'Employee selected · Admin confirming'
                      : 'Employee self-reported',
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color:
                      isAdminOnEmployeeRow
                          ? _accent.withOpacity(0.18)
                          : _primary.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(6),
                      border:
                      isAdminOnEmployeeRow
                          ? Border.all(color: _accent.withOpacity(0.5))
                          : null,
                    ),
                    child: Icon(
                      Icons.person_rounded,
                      size: 14,
                      color: isAdminOnEmployeeRow ? _accent : _primary,
                    ),
                  ),
                ),
              if (isAdminOnEmployeeRow)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Tooltip(
                    message: 'Admin confirming this selection',
                    child: Icon(
                      Icons.check_circle_rounded,
                      size: 15,
                      color: _accent,
                    ),
                  ),
                ),
              if (isSelfSelected &&
                  !isApiTrulyApproved &&
                  !isAdminOnEmployeeRow &&
                  approvalStatus == 'pending')
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Tooltip(
                    message: 'Pending admin approval',
                    child: Icon(
                      Icons.schedule_rounded,
                      size: 13,
                      color: _warning,
                    ),
                  ),
                ),
              if (isApprovedSelected)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Tooltip(
                    message: 'Admin approved',
                    child: const Icon(
                      Icons.verified_rounded,
                      size: 15,
                      color: _success,
                    ),
                  ),
                ),
              if (canEditApproved && isPreviouslyApproved && !isAdminSelected)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Tooltip(
                    message: 'Previously approved score',
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: _success.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: _success.withOpacity(0.4)),
                      ),
                      child: const Icon(
                        Icons.history_edu_rounded,
                        size: 13,
                        color: _success,
                      ),
                    ),
                  ),
                ),
              if (isAdminOnOtherRow && !canEditApproved)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Tooltip(
                    message: 'Admin selected (not yet submitted)',
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: _accent.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Icon(
                        Icons.admin_panel_settings_rounded,
                        size: 14,
                        color: _accent,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );

    return GestureDetector(
      onTap:
      isLocked
          ? null
          : () {
        _setSelectedScore(kraId, kpiId, {
          'score_id': lblId,
          'selected_score': lblScore is num ? lblScore.toDouble() : 0.0,
          'label': lblText,
          'is_override': !isSelfSelected,
        });
      },
      child: rowContent,
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // NON-SOP INFO CARD
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildNonSopInfoCard() {
    final taskName = _data['task_name']?.toString() ?? '';
    final lineName = _data['department']?.toString() ?? '';
    final rawDesc =
        (_todayStatus['tz_description'] ?? _data['description'])
            ?.toString()
            .trim() ??
            '';
    final actual = _data['actual_time'] as Map<String, dynamic>? ?? {};
    final totalHours = actual['total_hours']?.toString() ?? '';
    final starts = List.from(actual['start_times'] ?? []);
    final ends = List.from(actual['end_times'] ?? []);
    final actualStart = starts.isNotEmpty ? starts.first.toString() : '--';
    final actualEnd = ends.isNotEmpty ? ends.last.toString() : '--';
    final completionPct =
        _todayStatus['completion_percentage']?.toString() ?? '';
    final approvedPct = _todayStatus['approved_percentage']?.toString() ?? '';

    List<Map<String, dynamic>>? descMessages;
    String plainDesc = rawDesc;
    if (rawDesc.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawDesc);
        if (decoded is List) {
          descMessages =
              decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          plainDesc = '';
        }
      } catch (_) {}
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: _white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _accent.withOpacity(0.25)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: _accent.withOpacity(0.06),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(18),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: _accent.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(
                        Icons.work_outline_rounded,
                        size: 15,
                        color: _accent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            taskName.isNotEmpty ? taskName : 'Task',
                            style: const TextStyle(
                              fontSize: _fontSizeMedium,
                              fontWeight: FontWeight.w800,
                              color: _ink,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (lineName.isNotEmpty)
                            Text(
                              lineName,
                              style: const TextStyle(
                                fontSize: _fontSizeSmall,
                                color: _inkLight,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (completionPct.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: _primary.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Icon(
                                  Icons.person_rounded,
                                  size: 12,
                                  color: _primary,
                                ),
                                SizedBox(width: 5),
                                Text(
                                  'Reported',
                                  style: TextStyle(
                                    fontSize: _fontSizeSmall,
                                    fontWeight: FontWeight.w700,
                                    color: _primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (approvedPct.isNotEmpty &&
                            approvedPct != '0%' &&
                            approvedPct != '0.00%') ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: _success.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Icon(
                                  Icons.verified_rounded,
                                  size: 12,
                                  color: _success,
                                ),
                                SizedBox(width: 5),
                                Text(
                                  'Approved',
                                  style: TextStyle(
                                    fontSize: _fontSizeSmall,
                                    fontWeight: FontWeight.w700,
                                    color: _success,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (descMessages != null && descMessages.isNotEmpty) ...[
                      _label('Description', _primary),
                      const SizedBox(height: 10),
                      ...descMessages.map((m) => _buildDescMessageBubble(m)),
                    ] else if (plainDesc.isNotEmpty) ...[
                      _label('Description', _primary),
                      const SizedBox(height: 6),
                      Text(
                        plainDesc,
                        style: const TextStyle(
                          fontSize: _fontSizeBase,
                          color: _inkLight,
                          height: 1.55,
                        ),
                      ),
                      const SizedBox(height: 14),
                    ],
                    Container(height: 1, color: _border),
                    const SizedBox(height: 12),
                    _timeRow(
                      icon: Icons.play_circle_outline_rounded,
                      label: 'Actual',
                      value: '$actualStart → $actualEnd',
                      color: _teal,
                    ),
                    if (totalHours.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _timeRow(
                        icon: Icons.timer_outlined,
                        label: 'Time Spent',
                        value: totalHours,
                        color: _accent,
                        bold: true,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // NON-SOP APPROVAL
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildNonSopApprovalCard() {
    final selfScoreRaw =
        _todayStatus['completion_percentage']?.toString() ?? '0%';
    final taskName = _data['task_name']?.toString() ?? '';
    final rawDesc =
        (_todayStatus['tz_description'] ?? _data['description'])
            ?.toString()
            .trim() ??
            '';
    List<Map<String, dynamic>>? descMessages;
    String plainDesc = rawDesc;
    if (rawDesc.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawDesc);
        if (decoded is List) {
          descMessages =
              decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          plainDesc = '';
        }
      } catch (_) {}
    }
    final actual = _data['actual_time'] as Map<String, dynamic>? ?? {};
    final totalHours = actual['total_hours']?.toString() ?? '';
    final starts = List.from(actual['start_times'] ?? []);
    final ends = List.from(actual['end_times'] ?? []);
    final actualStart = starts.isNotEmpty ? starts.first.toString() : '--';
    final actualEnd = ends.isNotEmpty ? ends.last.toString() : '--';

    final approvedPct = _todayStatus['approved_percentage'];
    final existingApprovedScore =
    approvedPct != null
        ? approvedPct.toString().replaceAll('%', '').trim()
        : '';
    final bool alreadyApproved = false;
    final cardColor = _accent;

    return _sectionCard(
      icon: Icons.rate_review_rounded,
      title: 'Admin Approval',
      color: cardColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (taskName.isNotEmpty) ...[
                  Row(
                    children: [
                      const Icon(
                        Icons.task_alt_rounded,
                        size: 14,
                        color: _accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          taskName,
                          style: const TextStyle(
                            fontSize: _fontSizeBase,
                            fontWeight: FontWeight.w800,
                            color: _ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                if (descMessages != null && descMessages.isNotEmpty) ...[
                  ...descMessages.map((m) => _buildDescMessageBubble(m)),
                  const SizedBox(height: 6),
                ] else if (plainDesc.isNotEmpty) ...[
                  Text(
                    plainDesc,
                    style: const TextStyle(
                      fontSize: _fontSizeBase,
                      color: _inkLight,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Container(height: 1, color: _border),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _timeRow(
                        icon: Icons.play_circle_outline_rounded,
                        label: 'Actual',
                        value: '$actualStart → $actualEnd',
                        color: _teal,
                      ),
                    ),
                  ],
                ),
                if (totalHours.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _timeRow(
                    icon: Icons.timer_outlined,
                    label: 'Time Spent',
                    value: totalHours,
                    color: _accent,
                    bold: true,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _primary.withOpacity(0.06),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _primary.withOpacity(0.2)),
            ),
            child: Row(
              children: [
                const Icon(Icons.person_rounded, size: 16, color: _primary),
                const SizedBox(width: 10),
                const Text(
                  'Employee Reported Score',
                  style: TextStyle(fontSize: _fontSizeBase, color: _inkLight),
                ),
                const Spacer(),
                Text(
                  selfScoreRaw,
                  style: const TextStyle(
                    fontSize: _fontSizeLarge,
                    fontWeight: FontWeight.w800,
                    color: _primary,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),
          Text(
            alreadyApproved
                ? 'Enter New Approved Score (0–100)'
                : 'Enter Approved Score (0–100)',
            style: const TextStyle(
              fontSize: _fontSizeBase,
              fontWeight: FontWeight.w700,
              color: _inkLight,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _nonSopScoreCtrl,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(
                    fontSize: _fontSizeMedium,
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                  decoration: InputDecoration(
                    hintText:
                    alreadyApproved && existingApprovedScore.isNotEmpty
                        ? existingApprovedScore
                        : '0 – 100',
                    hintStyle: const TextStyle(
                      color: _inkLighter,
                      fontSize: _fontSizeBase,
                    ),
                    filled: true,
                    fillColor: _surface,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: _border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: _border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: cardColor, width: 1.5),
                    ),
                    suffixText: '%',
                    suffixStyle: const TextStyle(
                      color: _inkLight,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                height: 54,
                child: ElevatedButton.icon(
                  onPressed: _isSubmittingNonSop ? null : _submitNonSopApproval,
                  icon:
                  _isSubmittingNonSop
                      ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: _white,
                    ),
                  )
                      : Icon(
                    alreadyApproved
                        ? Icons.edit_note_rounded
                        : Icons.check_circle_rounded,
                    size: 18,
                  ),
                  label: Text(
                    _isSubmittingNonSop
                        ? 'Saving…'
                        : (alreadyApproved ? 'Update' : 'Approve'),
                    style: const TextStyle(
                      fontSize: _fontSizeBase,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: cardColor,
                    foregroundColor: _white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // SUBMIT APPROVAL BUTTON (SOP)
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildSubmitApprovalButton() {
    final buttonText =
    _isEditingApproved ? 'Update Approval' : 'Submit Approval';

    return SizedBox(
      width: double.infinity,
      height: 56,
      child: ElevatedButton.icon(
        onPressed: _isSubmitting ? null : _submitApproval,
        icon:
        _isSubmitting
            ? const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: _white,
          ),
        )
            : const Icon(Icons.check_circle_rounded, size: 20),
        label: Text(
          _isSubmitting ? 'Submitting…' : buttonText,
          style: const TextStyle(
            fontSize: _fontSizeMedium,
            fontWeight: FontWeight.w700,
          ),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: _hasAnyDecision ? _success : _inkLighter,
          foregroundColor: _white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          elevation: 0,
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // APPROVED BANNER
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildApprovedBanner() {
    final approvedAt = _todayStatus['approved_at']?.toString() ?? '';
    String editWindowText = '';
    if (_canEditApproved && !_isEditingApproved) {
      try {
        final lastUpdatedDt = DateTime.parse(
          _originalApprovedAt.replaceFirst(' ', 'T'),
        );
        final now = DateTime.now();
        final minutesLeft = 60 - now.difference(lastUpdatedDt).inMinutes;
        if (minutesLeft > 0) {
          editWindowText = ' • Edit available for ${minutesLeft} more min';
        }
      } catch (_) {}
    }

    String approvedAtFormatted = '';
    if (approvedAt.isNotEmpty) {
      try {
        final dt = DateTime.parse(approvedAt.replaceFirst(' ', 'T'));
        const months = [
          'Jan',
          'Feb',
          'Mar',
          'Apr',
          'May',
          'Jun',
          'Jul',
          'Aug',
          'Sep',
          'Oct',
          'Nov',
          'Dec',
        ];
        final day = dt.day.toString().padLeft(2, '0');
        final month = months[dt.month - 1];
        final year = dt.year;
        final hour =
        dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
        final minute = dt.minute.toString().padLeft(2, '0');
        final ampm = dt.hour >= 12 ? 'PM' : 'AM';
        approvedAtFormatted = '$day $month $year, $hour:$minute $ampm';
      } catch (_) {
        approvedAtFormatted = approvedAt;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [_accent.withOpacity(0.12), _accent.withOpacity(0.06)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _accent.withOpacity(0.35)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: _accent.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.verified_rounded,
                  color: _accent,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Task Fully Approved$editWindowText',
                      style: const TextStyle(
                        fontSize: _fontSizeMedium,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF1D4ED8),
                      ),
                    ),
                    if (approvedAtFormatted.isNotEmpty)
                      Text(
                        'Approved at $approvedAtFormatted',
                        style: TextStyle(
                          fontSize: _fontSizeSmall,
                          color: _accent.withOpacity(0.75),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Admin Comment Input ────────────────────────────────────────────────────
  Widget _buildAdminCommentInput() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Add a comment for the employee about this task',
          style: TextStyle(fontSize: _fontSizeBase, color: _inkLight),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _adminCommentCtrl,
          maxLines: 3,
          style: const TextStyle(fontSize: _fontSizeBase, color: _ink),
          decoration: InputDecoration(
            hintText: 'e.g. Good effort! Please focus on alignment next time…',
            hintStyle: const TextStyle(
              color: _inkLighter,
              fontSize: _fontSizeBase,
            ),
            filled: true,
            fillColor: _surface,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 14,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: _accent, width: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton.icon(
            onPressed: _isSubmittingComment ? null : _submitAdminComment,
            icon:
            _isSubmittingComment
                ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: _white,
              ),
            )
                : const Icon(Icons.send_rounded, size: 16),
            label: Text(
              _isSubmittingComment ? 'Saving…' : 'Save Comment',
              style: const TextStyle(
                fontSize: _fontSizeBase,
                fontWeight: FontWeight.w700,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _accent,
              foregroundColor: _white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 0,
            ),
          ),
        ),
      ],
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // ADMIN COMMENT CARD (pending tasks reviewed via snapshot)
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildAdminCommentCard() {
    final comment = _snapshotDescription;
    final pct = _snapshotApprovedPct;
    return _sectionCard(
      icon: Icons.rate_review_rounded,
      title: 'Admin Comment',
      color: _purple,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (comment != null && comment.isNotEmpty) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: _purple.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.comment_outlined,
                    size: 13,
                    color: _purple,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Comment',
                        style: TextStyle(
                          fontSize: _fontSizeSmall,
                          color: _inkLight,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _purple.withOpacity(0.05),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: _purple.withOpacity(0.18)),
                        ),
                        child: Text(
                          comment,
                          style: const TextStyle(
                            fontSize: _fontSizeBase,
                            color: _ink,
                            height: 1.55,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
          if (pct != null && pct.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: _purple.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.verified_rounded,
                    size: 13,
                    color: _purple,
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Admin Score',
                  style: TextStyle(fontSize: _fontSizeBase, color: _inkLight),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: _purple.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    pct,
                    style: const TextStyle(
                      fontSize: _fontSizeMedium,
                      fontWeight: FontWeight.w800,
                      color: _purple,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // PENDING / INCOMPLETE TASK UPDATE CARD
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildPendingTaskUpdateCard() {
    final existingDesc =
        (_todayStatus['tz_description'] ?? _data['description'])
            ?.toString()
            .trim() ??
            '';
    final existingScore = _todayStatus['approved_percentage']?.toString() ?? '';

    return _sectionCard(
      icon: Icons.edit_note_rounded,
      title: 'Update Pending Task',
      color: _orange,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: _orange.withOpacity(0.07),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _orange.withOpacity(0.25)),
            ),
            child: Row(
              children: const [
                Icon(Icons.info_outline_rounded, size: 16, color: _orange),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'This task is still in progress. Select KRA/KPI scores above, then save below.',
                    style: TextStyle(
                      fontSize: _fontSizeBase,
                      color: _inkLight,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _label('Description', _primary),
          const SizedBox(height: 10),
          TextField(
            controller: _pendingDescCtrl,
            maxLines: 4,
            textCapitalization: TextCapitalization.sentences,
            style: const TextStyle(fontSize: _fontSizeBase, color: _ink),
            decoration: InputDecoration(
              hintText:
              existingDesc.isNotEmpty
                  ? existingDesc
                  : 'Enter task description…',
              hintStyle: const TextStyle(
                color: _inkLighter,
                fontSize: _fontSizeBase,
              ),
              filled: true,
              fillColor: _surface,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: _border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: _orange, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: ElevatedButton.icon(
              onPressed:
              _isSubmittingPendingUpdate ? null : _submitPendingTaskUpdate,
              icon:
              _isSubmittingPendingUpdate
                  ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: _white,
                ),
              )
                  : const Icon(Icons.save_rounded, size: 18),
              label: Text(
                _isSubmittingPendingUpdate ? 'Saving…' : 'Save Update',
                style: const TextStyle(
                  fontSize: _fontSizeBase,
                  fontWeight: FontWeight.w700,
                ),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _orange,
                foregroundColor: _white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // INLINE SNAPSHOT CARD (below KRA card when approved but not completed)
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildInlineSnapshotCard() {
    final comment = _snapshotDescription;
    final pct = _snapshotApprovedPct;

    return Container(
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _purple.withOpacity(0.25)),
        boxShadow: [
          BoxShadow(
            color: _purple.withOpacity(0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: _purple.withOpacity(0.07),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: _purple.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.rate_review_rounded,
                    size: 14,
                    color: _purple,
                  ),
                ),
                const SizedBox(width: 10),
                const Text(
                  'Admin Comment',
                  style: TextStyle(
                    fontSize: _fontSizeBase,
                    fontWeight: FontWeight.w800,
                    color: _purple,
                  ),
                ),
              ],
            ),
          ),
          Container(height: 1, color: _purple.withOpacity(0.12)),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (comment != null && comment.isNotEmpty) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: _purple.withOpacity(0.10),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: const Icon(
                          Icons.comment_outlined,
                          size: 12,
                          color: _purple,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _purple.withOpacity(0.05),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _purple.withOpacity(0.18),
                            ),
                          ),
                          child: Text(
                            comment,
                            style: const TextStyle(
                              fontSize: _fontSizeBase,
                              color: _ink,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (pct != null && pct.isNotEmpty) ...[
                  if (comment != null && comment.isNotEmpty)
                    const SizedBox(height: 12),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: _purple.withOpacity(0.10),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: const Icon(
                          Icons.verified_rounded,
                          size: 12,
                          color: _purple,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        'Admin Score',
                        style: TextStyle(
                          fontSize: _fontSizeBase,
                          color: _inkLight,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _purple.withOpacity(0.10),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          pct,
                          style: const TextStyle(
                            fontSize: _fontSizeMedium,
                            fontWeight: FontWeight.w800,
                            color: _purple,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // MESSAGE FAB
  // ══════════════════════════════════════════════════════════════════════════
  Widget _buildMessageFAB() {
    final tzRaw = _todayStatus['tz_description']?.toString() ?? '';
    int adminCount = 0;
    if (tzRaw.isNotEmpty) {
      try {
        adminCount = '"admin"'.allMatches(tzRaw).length;
      } catch (_) {}
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        FloatingActionButton(
          onPressed: _showCommentSheet,
          backgroundColor: _accent,
          foregroundColor: _white,
          elevation: 4,
          child: const Icon(Icons.chat_bubble_rounded, size: 24),
        ),
        if (adminCount > 0)
          Positioned(
            top: -4,
            right: -4,
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: const BoxDecoration(
                color: _danger,
                shape: BoxShape.circle,
              ),
              constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
              child: Text(
                '$adminCount',
                style: const TextStyle(
                  color: _white,
                  fontSize: _fontSizeSmall,
                  fontWeight: FontWeight.w800,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
      ],
    );
  }

  List<Map<String, dynamic>> _parseTzDescription() {
    final tzRaw =
        (_todayStatus['tz_description'] ?? _data['description'])
            ?.toString()
            .trim() ??
            '';
    if (tzRaw.isEmpty) return [];
    try {
      final decoded = jsonDecode(tzRaw) as List<dynamic>;
      final List<Map<String, dynamic>> messages = [];
      for (final item in decoded) {
        if (item is! Map) continue;
        if (item.containsKey('user')) {
          messages.add({
            'type': 'user',
            'text': item['user']?.toString() ?? '',
            'timestamp': '',
          });
        } else if (item.containsKey('admin')) {
          messages.add({
            'type': 'admin',
            'text': item['admin']?.toString() ?? '',
            'added_by': item['added_by']?.toString() ?? '',
            'timestamp': item['timestamp']?.toString() ?? '',
          });
        }
      }
      return messages;
    } catch (_) {
      if (tzRaw.isEmpty) return [];
      return [
        {'type': 'user', 'text': tzRaw, 'timestamp': ''},
      ];
    }
  }

  String _formatTs(String ts) {
    if (ts.isEmpty) return '';
    try {
      final dt = DateTime.parse(ts.replaceFirst(' ', 'T'));
      final months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      final h = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
      final m = dt.minute.toString().padLeft(2, '0');
      final ampm = dt.hour >= 12 ? 'PM' : 'AM';
      return '${dt.day} ${months[dt.month - 1]}, $h:$m $ampm';
    } catch (_) {
      return ts.length > 16 ? ts.substring(0, 16) : ts;
    }
  }

  void _showCommentSheet() {
    final ScrollController chatScrollCtrl = ScrollController();

    void scrollToBottom() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (chatScrollCtrl.hasClients) {
          chatScrollCtrl.animateTo(
            chatScrollCtrl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder:
          (_) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final messages = _parseTzDescription();
          scrollToBottom();

          return DraggableScrollableSheet(
            initialChildSize: 0.80,
            minChildSize: 0.50,
            maxChildSize: 0.95,
            expand: false,
            builder:
                (_, __) => Container(
              decoration: const BoxDecoration(
                color: Color(0xFFEEF2FF),
                borderRadius: BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
              ),
              child: Column(
                children: [
                  Container(
                    decoration: const BoxDecoration(
                      color: Color(0xFF3B6FFF),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    child: Column(
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 5,
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.35),
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.18),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.task_alt_rounded,
                                size: 18,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _data['task_name']?.toString() ??
                                        'Task',
                                    style: const TextStyle(
                                      fontSize: _fontSizeMedium,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    '${_data['employee_name'] ?? ''} • ${_data['department'] ?? ''}',
                                    style: TextStyle(
                                      fontSize: _fontSizeSmall,
                                      color: Colors.white.withOpacity(
                                        0.75,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            GestureDetector(
                              onTap: () => Navigator.pop(ctx),
                              child: const Icon(
                                Icons.close_rounded,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child:
                    messages.isEmpty
                        ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 48,
                            color: _inkLighter.withOpacity(0.5),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'No messages yet.',
                            style: TextStyle(
                              color: _inkLight,
                              fontSize: _fontSizeBase,
                            ),
                          ),
                        ],
                      ),
                    )
                        : ListView.builder(
                      controller: chatScrollCtrl,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 16,
                      ),
                      itemCount: messages.length,
                      itemBuilder: (_, i) {
                        final msg = messages[i];
                        final isAdmin = msg['type'] == 'admin';
                        return _buildChatBubble(
                          isAdmin: isAdmin,
                          text: msg['text']?.toString() ?? '',
                          senderName:
                          isAdmin
                              ? (msg['added_by']
                              ?.toString() ??
                              'Admin')
                              : (_data['employee_name']
                              ?.toString() ??
                              'Employee'),
                          timestamp: _formatTs(
                            msg['timestamp']?.toString() ?? '',
                          ),
                        );
                      },
                    ),
                  ),
                  Container(
                    color: const Color(0xFFEEF2FF),
                    padding: EdgeInsets.only(
                      left: 10,
                      right: 10,
                      top: 10,
                      bottom: MediaQuery.of(ctx).viewInsets.bottom + 12,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Container(
                            decoration: BoxDecoration(
                              color: _white,
                              borderRadius: BorderRadius.circular(26),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.08),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                            ),
                            child: TextField(
                              controller: _adminCommentCtrl,
                              maxLines: 4,
                              minLines: 1,
                              textCapitalization:
                              TextCapitalization.sentences,
                              style: const TextStyle(
                                fontSize: _fontSizeBase,
                                color: _ink,
                              ),
                              decoration: const InputDecoration(
                                hintText: 'Type a message…',
                                hintStyle: TextStyle(
                                  color: _inkLighter,
                                  fontSize: _fontSizeBase,
                                ),
                                border: InputBorder.none,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 18,
                                  vertical: 12,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        GestureDetector(
                          onTap:
                          _isSubmittingComment
                              ? null
                              : () async {
                            setSheetState(() {});
                            await _submitAdminComment();
                            if (mounted) {
                              setSheetState(() {});
                              scrollToBottom();
                            }
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              color:
                              _isSubmittingComment
                                  ? _inkLighter
                                  : _accent,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.15),
                                  blurRadius: 4,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child:
                            _isSubmittingComment
                                ? const Padding(
                              padding: EdgeInsets.all(14),
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                                : const Icon(
                              Icons.send_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ).whenComplete(() => chatScrollCtrl.dispose());
  }

  Widget _buildChatBubble({
    required bool isAdmin,
    required String text,
    required String senderName,
    required String timestamp,
  }) {
    const Color adminBubble = Color(0xFFDCE8FF);
    const Color userBubble = Color(0xFFFFFFFF);
    const Color adminName = Color(0xFF1D4ED8);
    const Color userName = Color(0xFF3B6FFF);

    return Align(
      alignment: isAdmin ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: EdgeInsets.only(
          bottom: 8,
          left: isAdmin ? 48 : 0,
          right: isAdmin ? 0 : 48,
        ),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        decoration: BoxDecoration(
          color: isAdmin ? adminBubble : userBubble,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft:
            isAdmin ? const Radius.circular(16) : const Radius.circular(5),
            bottomRight:
            isAdmin ? const Radius.circular(5) : const Radius.circular(16),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.07),
              blurRadius: 3,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment:
          isAdmin ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              senderName,
              style: TextStyle(
                fontSize: _fontSizeSmall,
                fontWeight: FontWeight.w700,
                color: isAdmin ? adminName : userName,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              text,
              style: const TextStyle(
                fontSize: _fontSizeBase,
                color: Color(0xFF111318),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 5),
            if (timestamp.isNotEmpty)
              Text(
                timestamp,
                style: TextStyle(
                  fontSize: _fontSizeSmall,
                  color: Colors.black.withOpacity(0.42),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ══════════════════════════════════════════════════════════════════════════
  // SHARED MICRO-WIDGETS
  // ══════════════════════════════════════════════════════════════════════════

  Widget _sectionCard({
    required IconData icon,
    required String title,
    required Color color,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, size: 16, color: color),
                ),
                const SizedBox(width: 10),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: _fontSizeMedium,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
          Container(height: 1, color: _border),
          Padding(padding: const EdgeInsets.all(16), child: child),
        ],
      ),
    );
  }

  Widget _timeRow({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
    bool bold = false,
  }) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color.withOpacity(0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 14, color: color),
        ),
        const SizedBox(width: 10),
        Text(
          label,
          style: const TextStyle(fontSize: _fontSizeBase, color: _inkLight),
        ),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            fontSize: _fontSizeBase,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildProgressRow(
      String label,
      double value,
      String display,
      Color barColor,
      ) {
    if (value < 0) value = 0;
    final clampedValue = value.clamp(0.0, 100.0);

    return Row(
      children: [
        SizedBox(
          width: 72,
          child: Text(
            label,
            style: const TextStyle(fontSize: _fontSizeSmall, color: _inkLight),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: clampedValue / 100,
              minHeight: 6,
              backgroundColor: _border,
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 48,
          child: Text(
            display,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: _fontSizeSmall,
              fontWeight: FontWeight.w700,
              color: barColor,
            ),
          ),
        ),
      ],
    );
  }

  Widget _infoChip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: _fontSizeSmall,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String text, Color color) => Row(
    children: [
      Container(
        width: 4,
        height: 14,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
      const SizedBox(width: 8),
      Text(
        text,
        style: TextStyle(
          fontSize: _fontSizeBase,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    ],
  );
}

// ── Extension ──────────────────────────────────────────────────────────────────
extension StringCapitalize on String {
  String capitalize() =>
      isEmpty ? this : '${this[0].toUpperCase()}${substring(1)}';
}