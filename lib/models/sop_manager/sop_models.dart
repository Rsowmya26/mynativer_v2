// lib/models/sop_models.dart
class Employee {
  final String id;
  final String name;
  final String designation;
  final String email;

  Employee({
    required this.id,
    required this.name,
    required this.designation,
    required this.email,
  });

  factory Employee.fromJson(Map<String, dynamic> json) {
    // The API returns designation_name, not designation
    final designationValue =
        json['designation_name']?.toString() ??
        json['designation']?.toString() ??
        'Not Assigned';

    return Employee(
      id: json['employee_id']?.toString() ?? '',
      name: json['employee_name']?.toString() ?? '',
      designation: designationValue,
      email: json['employee_mail_id']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'employee_id': id,
      'employee_name': name,
      'designation_name': designation,
      'employee_mail_id': email,
    };
  }
}

class SopTask {
  final int id;
  final String employeeId;
  final String employeeName;
  final String designation;
  final String department;
  final String taskName;
  final String? startTime;
  final String? endTime;
  final int bufferTime;
  final String description;
  final String objective;
  final double totalWeightage;
  final bool isActive;
  final String frequencyType;
  final Map<String, dynamic>? frequencyConfig;
  final List<KeyResultArea> keyResultAreas;

  SopTask({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.designation,
    required this.department,
    required this.taskName,
    this.startTime,
    this.endTime,
    required this.bufferTime,
    required this.description,
    required this.objective,
    required this.totalWeightage,
    required this.isActive,
    required this.frequencyType,
    this.frequencyConfig,
    required this.keyResultAreas,
  });

  factory SopTask.fromJson(Map<String, dynamic> json) {
    return SopTask(
      id: json['id'] ?? 0,
      employeeId: json['employee_id']?.toString() ?? '',
      employeeName: json['employee_name']?.toString() ?? '',
      designation: json['designation']?.toString() ?? '',
      department: json['department']?.toString() ?? '',
      taskName: json['task_name']?.toString() ?? '',
      startTime: json['start_time']?.toString(),
      endTime: json['end_time']?.toString(),
      bufferTime: json['buffer_time'] ?? 0,
      description: json['description']?.toString() ?? '',
      objective: json['objective']?.toString() ?? '',
      totalWeightage: (json['total_weightage'] ?? 0).toDouble(),
      isActive: json['is_active'] == 1,
      frequencyType: json['frequency']?['type']?.toString() ?? 'daily',
      frequencyConfig: json['frequency']?['config'],
      keyResultAreas:
          (json['key_result_areas'] as List? ?? [])
              .map((kra) => KeyResultArea.fromJson(kra as Map<String, dynamic>))
              .toList(),
    );
  }

  String getFrequencyDisplay() {
    if (frequencyType == 'daily') return 'Daily';
    if (frequencyType == 'weekly') {
      try {
        final days = frequencyConfig?['days'] as List?;
        if (days != null && days.isNotEmpty) {
          const dayNames = [
            '',
            'Mon',
            'Tue',
            'Wed',
            'Thu',
            'Fri',
            'Sat',
            'Sun',
          ];
          final dayStrings = days.map((d) => dayNames[d as int]).join(', ');
          return 'Weekly: $dayStrings';
        }
      } catch (_) {}
      return 'Weekly';
    }
    if (frequencyType == 'monthly') {
      try {
        final segments = frequencyConfig?['segments'] as List?;
        if (segments != null) {
          return 'Monthly: ${segments.length} segments';
        }
      } catch (_) {}
      return 'Monthly';
    }
    return frequencyType;
  }

  SopTask copyWith({
    int? id,
    String? employeeId,
    String? employeeName,
    String? designation,
    String? department,
    String? taskName,
    String? startTime,
    String? endTime,
    int? bufferTime,
    String? description,
    String? objective,
    double? totalWeightage,
    bool? isActive,
    String? frequencyType,
    Map<String, dynamic>? frequencyConfig,
    List<KeyResultArea>? keyResultAreas,
  }) {
    return SopTask(
      id: id ?? this.id,
      employeeId: employeeId ?? this.employeeId,
      employeeName: employeeName ?? this.employeeName,
      designation: designation ?? this.designation,
      department: department ?? this.department,
      taskName: taskName ?? this.taskName,
      startTime: startTime ?? this.startTime,
      endTime: endTime ?? this.endTime,
      bufferTime: bufferTime ?? this.bufferTime,
      description: description ?? this.description,
      objective: objective ?? this.objective,
      totalWeightage: totalWeightage ?? this.totalWeightage,
      isActive: isActive ?? this.isActive,
      frequencyType: frequencyType ?? this.frequencyType,
      frequencyConfig: frequencyConfig ?? this.frequencyConfig,
      keyResultAreas: keyResultAreas ?? this.keyResultAreas,
    );
  }
}

class KeyResultArea {
  final int? id;
  final String kraName;
  final double weightage;
  final String department;
  final List<KpiIndicator> kpiIndicators;

  KeyResultArea({
    this.id,
    required this.kraName,
    required this.weightage,
    required this.department,
    required this.kpiIndicators,
  });

  factory KeyResultArea.fromJson(Map<String, dynamic> json) {
    return KeyResultArea(
      id: json['id'],
      kraName: json['kra_name']?.toString() ?? '',
      weightage: (json['weightage'] ?? 0).toDouble(),
      department: json['department']?.toString() ?? '',
      kpiIndicators:
          (json['kpi_indicators'] as List? ?? [])
              .map((kpi) => KpiIndicator.fromJson(kpi as Map<String, dynamic>))
              .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'kra_name': kraName,
      'weightage': weightage,
      'department': department,
      'kpi_indicators': kpiIndicators.map((kpi) => kpi.toJson()).toList(),
    };
  }
}

class KpiIndicator {
  final int? id;
  final String kpiName;
  final double targetValue;
  final List<ScoreLabel> scoreLabels;

  KpiIndicator({
    this.id,
    required this.kpiName,
    required this.targetValue,
    required this.scoreLabels,
  });

  factory KpiIndicator.fromJson(Map<String, dynamic> json) {
    return KpiIndicator(
      id: json['id'],
      kpiName: json['kpi_name']?.toString() ?? '',
      targetValue: (json['target_value'] ?? 0).toDouble(),
      scoreLabels:
          (json['score_labels'] as List? ?? [])
              .map(
                (score) => ScoreLabel.fromJson(score as Map<String, dynamic>),
              )
              .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (id != null) 'id': id,
      'kpi_name': kpiName,
      'target_value': targetValue,
      'score_labels': scoreLabels.map((score) => score.toJson()).toList(),
    };
  }
}

class ScoreLabel {
  final int? id;
  final String label;
  final double score;

  ScoreLabel({this.id, required this.label, required this.score});

  factory ScoreLabel.fromJson(Map<String, dynamic> json) {
    return ScoreLabel(
      id: json['id'],
      label: json['label']?.toString() ?? '',
      score: (json['score'] ?? 0).toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {if (id != null) 'id': id, 'label': label, 'score': score};
  }
}
