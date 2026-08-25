// lib/screens/employee_sop/task_info_sheet.dart
// Shared task-info bottom sheet, used by both the employee task list screen
// (avatar tap) and the employee task detail screen (app bar info action).
import 'dart:convert';
import 'package:flutter/material.dart';

// ─────────────────────────────────────────────────────────────────────────────
// ─────────────────────────────────────────────────────────────────────────────
// TASK INFO SHEET (same as before)
// ─────────────────────────────────────────────────────────────────────────────
class TaskInfoSheet extends StatelessWidget {
  final String taskName;
  final String description;
  final String objective;
  final bool isSop;
  final Color accentColor;
  final String scheduledStart;
  final String scheduledEnd;
  final List<String> actualStarts;
  final List<String> actualEnds;
  final String totalHours;
  final bool isCompleted;
  final bool isApproved;
  final String selfScoreRaw;
  final String? approvedScoreRaw;
  final String taskStatus;
  final String department;
  final String designation;
  final String lineName;
  final String frequencyType;
  final dynamic totalWeightage;
  final bool isScheduledOverlap;
  final bool isActualOverlap;
  final bool isOverrun;
  final int overrunMinutes;
  final List<dynamic> overrunAffects;
  final List<dynamic> kras;
  final String? adminComment;
  final String? snapshotApprovedPct;

  const TaskInfoSheet({
    required this.taskName,
    required this.description,
    required this.objective,
    required this.isSop,
    required this.accentColor,
    required this.scheduledStart,
    required this.scheduledEnd,
    required this.actualStarts,
    required this.actualEnds,
    required this.totalHours,
    required this.isCompleted,
    required this.isApproved,
    required this.selfScoreRaw,
    this.approvedScoreRaw,
    required this.taskStatus,
    required this.department,
    required this.designation,
    required this.lineName,
    required this.frequencyType,
    required this.totalWeightage,
    required this.isScheduledOverlap,
    required this.isActualOverlap,
    required this.isOverrun,
    required this.overrunMinutes,
    required this.overrunAffects,
    required this.kras,
    this.adminComment,
    this.snapshotApprovedPct,
  });

  static const double _fontSizeBase = 14;
  static const double _fontSizeSmall = 12;
  static const double _fontSizeMedium = 15;
  static const double _fontSizeLarge = 17;

  static const Color _white = Color(0xFFFFFFFF);
  static const Color _accent = Color(0xFF3B6FFF);
  static const Color _ink = Color(0xFF111318);
  static const Color _inkLight = Color(0xFF6B7280);
  static const Color _inkLighter = Color(0xFFB0B8C8);
  static const Color _surface = Color(0xFFF2F4FA);
  static const Color _border = Color(0xFFE4E8F0);
  static const Color _success = Color(0xFF10B981);
  static const Color _warning = Color(0xFFF59E0B);
  static const Color _danger = Color(0xFFEF4444);
  static const Color _primary = Color(0xFF6366F1);
  static const Color _orange = Color(0xFFF97316);
  static const Color _purple = Color(0xFF8B5CF6);
  static const Color _teal = Color(0xFF14B8A6);

  Color get _statusColor {
    if (isApproved) return _success;
    switch (taskStatus) {
      case 'submitted_pending_approval':
        return _warning;
      case 'approved':
        return _success;
      case 'overdue':
        return _danger;
      case 'draft_incomplete':
        return _orange;
      default:
        return isCompleted ? _teal : _inkLighter;
    }
  }

  IconData get _statusIcon {
    if (isApproved) return Icons.verified_rounded;
    switch (taskStatus) {
      case 'submitted_pending_approval':
        return Icons.pending_actions_rounded;
      case 'approved':
        return Icons.verified_rounded;
      case 'overdue':
        return Icons.warning_amber_rounded;
      case 'draft_incomplete':
        return Icons.edit_note_rounded;
      default:
        return isCompleted
            ? Icons.task_alt_rounded
            : Icons.radio_button_unchecked_rounded;
    }
  }

  String get _statusLabel {
    if (isApproved) return 'Approved';
    switch (taskStatus) {
      case 'submitted_pending_approval':
        return 'Pending Approval';
      case 'approved':
        return 'Approved';
      case 'overdue':
        return 'Overdue';
      case 'draft_incomplete':
        return 'Draft';
      default:
        return isCompleted ? 'Completed' : 'Not Started';
    }
  }

  double _parsePct(String raw) =>
      (double.tryParse(raw.replaceAll('%', '').trim()) ?? 0.0).clamp(
        0.0,
        100.0,
      );

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.88,
      minChildSize: 0.40,
      maxChildSize: 0.95,
      expand: false,
      builder:
          (_, scrollCtrl) => Container(
        decoration: const BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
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
                  const Expanded(
                    child: Text(
                      'Task Details',
                      style: TextStyle(
                        fontSize: _fontSizeMedium,
                        fontWeight: FontWeight.w800,
                        color: _ink,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: _white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _border),
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: _inkLight,
                      ),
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
                  if ((adminComment != null && adminComment!.isNotEmpty) ||
                      (snapshotApprovedPct != null &&
                          snapshotApprovedPct!.isNotEmpty)) ...[
                    const SizedBox(height: 14),
                    _buildAdminCommentCard(),
                  ],
                  const SizedBox(height: 14),
                  _buildMetaCard(),
                  const SizedBox(height: 14),
                  _buildTimeCard(),
                  if (isScheduledOverlap ||
                      isActualOverlap ||
                      isOverrun) ...[
                    const SizedBox(height: 14),
                    _buildOverlapCard(),
                  ],
                  const SizedBox(height: 14),
                  _buildDescriptionCard(),
                  if (kras.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    _buildKraCard(),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderCard() {
    final selfPct = _parsePct(selfScoreRaw);
    final approvedPct = _parsePct(approvedScoreRaw ?? '0%');
    final typeColor = _accent;
    final typeLabel = isSop ? 'SOP' : 'NON-SOP';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _statusColor.withOpacity(0.3), width: 1.5),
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
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: typeColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  typeLabel,
                  style: TextStyle(
                    fontSize: _fontSizeSmall,
                    fontWeight: FontWeight.w800,
                    color: typeColor,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _statusColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_statusIcon, size: 14, color: _statusColor),
                    const SizedBox(width: 6),
                    Text(
                      _statusLabel,
                      style: TextStyle(
                        fontSize: _fontSizeSmall,
                        fontWeight: FontWeight.w700,
                        color: _statusColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            taskName,
            style: const TextStyle(
              fontSize: _fontSizeLarge,
              fontWeight: FontWeight.w800,
              color: _ink,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (frequencyType.isNotEmpty)
                _infoChip(
                  Icons.repeat_rounded,
                  frequencyType[0].toUpperCase() + frequencyType.substring(1),
                  _teal,
                ),
              if (isCompleted)
                _infoChip(Icons.task_alt_rounded, 'Completed', _success),
              if (isApproved)
                _infoChip(Icons.verified_rounded, 'Approved', _success),
              if (isScheduledOverlap)
                _infoChip(Icons.call_merge_rounded, 'Sched. Overlap', _warning),
              if (isActualOverlap)
                _infoChip(Icons.call_merge_rounded, 'Actual Overlap', _orange),
              if (isOverrun)
                _infoChip(
                  Icons.timer_off_rounded,
                  'Overrun +${overrunMinutes}m',
                  _danger,
                ),
            ],
          ),
          const SizedBox(height: 16),
          _buildProgressRow('Reported', selfPct, selfScoreRaw, _primary),
          const SizedBox(height: 10),
          _buildProgressRow(
            'Approved',
            approvedPct,
            approvedScoreRaw ?? '0%',
            _success,
          ),
        ],
      ),
    );
  }

  Widget _buildAdminCommentCard() {
    return _sectionCard(
      icon: Icons.rate_review_rounded,
      title: 'Admin Comment',
      color: _purple,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (adminComment != null && adminComment!.isNotEmpty) ...[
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
                    size: 14,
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
                          adminComment!,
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
        ],
      ),
    );
  }

  Widget _buildTimeCard() {
    final hasActual = actualStarts.isNotEmpty;

    return _sectionCard(
      icon: Icons.access_time_filled_rounded,
      title: 'Time Details',
      color: _accent,
      child: Column(
        children: [
          if (isSop) ...[
            _timeRow(
              icon: Icons.schedule_outlined,
              label: 'Scheduled',
              value:
              scheduledStart.isNotEmpty && scheduledEnd.isNotEmpty
                  ? '$scheduledStart  →  $scheduledEnd'
                  : '--',
              color: _accent,
            ),
          ],
          if (hasActual) ...[
            const Divider(height: 18, color: Color(0xFFECEFF6)),
            ...List.generate(actualStarts.length, (i) {
              final s = actualStarts[i];
              final e = i < actualEnds.length ? actualEnds[i] : '--';
              return Padding(
                padding: EdgeInsets.only(
                  bottom: i < actualStarts.length - 1 ? 8 : 0,
                ),
                child: _timeRow(
                  icon: Icons.play_circle_outline_rounded,
                  label: 'Actual${actualStarts.length > 1 ? ' #${i + 1}' : ''}',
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

  Widget _buildMetaCard() {
    final weightageStr = totalWeightage != null ? '$totalWeightage pts' : '--';
    final rows = <MetaRowData>[
      if (department.isNotEmpty)
        MetaRowData(Icons.business_rounded, 'Department', department, _teal),
      if (designation.isNotEmpty)
        MetaRowData(Icons.badge_rounded, 'Designation', designation, _accent),
      if (lineName.isNotEmpty)
        MetaRowData(Icons.timeline_rounded, 'Line', lineName, _primary),
      MetaRowData(Icons.star_rounded, 'Weightage', weightageStr, _orange),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return _sectionCard(
      icon: Icons.info_rounded,
      title: 'Task Meta',
      color: _teal,
      child: Column(
        children:
        rows.asMap().entries.map((e) {
          final isLast = e.key == rows.length - 1;
          return Column(
            children: [
              _timeRow(
                icon: e.value.icon,
                label: e.value.label,
                value: e.value.value,
                color: e.value.color,
              ),
              if (!isLast)
                const Divider(height: 14, color: Color(0xFFECEFF6)),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildOverlapCard() {
    return _sectionCard(
      icon: Icons.call_merge_rounded,
      title: 'Overlap & Overrun',
      color: _warning,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (isScheduledOverlap)
                _flagChip(
                  Icons.call_merge_rounded,
                  'Scheduled Overlap',
                  _warning,
                ),
              if (isActualOverlap)
                _flagChip(Icons.call_merge_rounded, 'Actual Overlap', _orange),
              if (isOverrun)
                _flagChip(
                  Icons.timer_off_rounded,
                  'Overrun +${overrunMinutes} min',
                  _danger,
                ),
              if (!isScheduledOverlap && !isActualOverlap && !isOverrun)
                _flagChip(
                  Icons.check_circle_rounded,
                  'No Overlap / Overrun',
                  _success,
                ),
            ],
          ),
          if (isOverrun && overrunAffects.isNotEmpty) ...[
            const SizedBox(height: 14),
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
              final m = item as Map<String, dynamic>;
              final name = m['task_name']?.toString() ?? '';
              final start = m['scheduled_start']?.toString() ?? '';
              final end = m['scheduled_end']?.toString() ?? '';
              final impact = m['impact_minutes'];
              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _danger.withOpacity(0.05),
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
                            fontWeight: FontWeight.w800,
                            color: _danger,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            }).toList(),
          ],
        ],
      ),
    );
  }

  Widget _buildKraCard() {
    final completedKras = kras.where((k) => k['completed'] == true).length;
    final totalKras = kras.length;
    return _sectionCard(
      icon: Icons.track_changes_rounded,
      title: 'Key Result Areas ($completedKras/$totalKras done)',
      color: _primary,
      child: Column(
        children:
        kras.asMap().entries.map((entry) {
          final kra = entry.value as Map<String, dynamic>;
          final kraName = kra['kra_name']?.toString() ?? '';
          final weightage = kra['weightage'];
          final done = kra['completed'] == true;
          final dept = kra['department']?.toString() ?? '';
          final chipColor = done ? _success : _danger;
          final isLast = entry.key == kras.length - 1;
          return Column(
            children: [
              Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: chipColor.withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      done
                          ? Icons.check_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 14,
                      color: chipColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          kraName,
                          style: TextStyle(
                            fontSize: _fontSizeBase,
                            fontWeight: FontWeight.w700,
                            color: done ? _ink : _inkLight,
                          ),
                        ),
                        if (dept.isNotEmpty)
                          Text(
                            dept,
                            style: const TextStyle(
                              fontSize: _fontSizeSmall,
                              color: _inkLight,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (weightage != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _primary.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${weightage}pt',
                        style: const TextStyle(
                          fontSize: _fontSizeSmall,
                          fontWeight: FontWeight.w700,
                          color: _primary,
                        ),
                      ),
                    ),
                ],
              ),
              if (!isLast)
                const Divider(height: 16, color: Color(0xFFECEFF6)),
            ],
          );
        }).toList(),
      ),
    );
  }

  Widget _buildDescriptionCard() {
    final hasObjective = objective.isNotEmpty;
    final hasDesc = description.isNotEmpty;

    List<Map<String, dynamic>>? descMessages;
    String plainDesc = description;
    if (hasDesc) {
      try {
        final decoded = jsonDecode(description);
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
          if (hasObjective) ...[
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
            if (hasDesc) const SizedBox(height: 14),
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
          if (!hasObjective && !hasDesc)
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
            blurRadius: 10,
            offset: const Offset(0, 3),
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
    final clamped = value.clamp(0.0, 100.0);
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
              value: clamped / 100,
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
        border: Border.all(color: color.withOpacity(0.22)),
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

  Widget _flagChip(IconData icon, String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: color.withOpacity(0.08),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: color.withOpacity(0.22)),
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

class MetaRowData {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  const MetaRowData(this.icon, this.label, this.value, this.color);
}