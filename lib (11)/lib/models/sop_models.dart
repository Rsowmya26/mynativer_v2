// lib/models/sop_models.dart

class SopTask {
  final String id;
  final String taskName;
  final String department;
  final String objective;
  final String description;
  final List<Kra> keyResultAreas;
  final String? startTime;
  final String? endTime;
  final bool isCompleted;
  double calculatedProgress;
  final DateTime? completionDate;
  final String? instanceId;
  final bool isAdditionalInstance;
  final int instanceNumber;
  final String? originalSopId;
  final Map<String, dynamic>? todayCompletion;

  SopTask({
    required this.id,
    required this.taskName,
    required this.department,
    required this.objective,
    required this.description,
    required this.keyResultAreas,
    this.startTime,
    this.endTime,
    this.isCompleted = false,
    this.calculatedProgress = 0,
    this.completionDate,
    this.instanceId,
    this.isAdditionalInstance = false,
    this.instanceNumber = 1,
    this.originalSopId,
    this.todayCompletion,
  });

  factory SopTask.fromJson(Map<String, dynamic> json) {
    List<Kra> kras = [];
    if (json['key_result_areas'] != null) {
      kras =
          (json['key_result_areas'] as List)
              .map((kra) => Kra.fromJson(kra))
              .toList();
    }

    return SopTask(
      id: json['id']?.toString() ?? '',
      taskName: json['task_name'] ?? '',
      department: json['department'] ?? '',
      objective: json['objective'] ?? '',
      description: json['description'] ?? '',
      keyResultAreas: kras,
      startTime: json['start_time'],
      endTime: json['end_time'],
      isCompleted: json['isCompleted'] ?? false,
      calculatedProgress: (json['calculatedProgress'] ?? 0).toDouble(),
      completionDate:
          json['completion_date'] != null
              ? DateTime.tryParse(json['completion_date'])
              : null,
      instanceId: json['instanceId'],
      isAdditionalInstance: json['isAdditionalInstance'] ?? false,
      instanceNumber: json['instanceNumber'] ?? 1,
      originalSopId: json['originalSopId'],
      todayCompletion: json['today_completion'],
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'task_name': taskName,
    'department': department,
    'objective': objective,
    'description': description,
    'key_result_areas': keyResultAreas.map((k) => k.toJson()).toList(),
    'start_time': startTime,
    'end_time': endTime,
    'isCompleted': isCompleted,
    'calculatedProgress': calculatedProgress,
    'completion_date': completionDate?.toIso8601String(),
    'instanceId': instanceId,
    'isAdditionalInstance': isAdditionalInstance,
    'instanceNumber': instanceNumber,
    'originalSopId': originalSopId,
    'today_completion': todayCompletion,
  };
}

class Kra {
  final String id;
  final String kraName;
  final double weightage;
  final List<Kpi> kpiIndicators;
  final String? department;

  Kra({
    required this.id,
    required this.kraName,
    required this.weightage,
    required this.kpiIndicators,
    this.department,
  });

  factory Kra.fromJson(Map<String, dynamic> json) {
    List<Kpi> kpis = [];
    if (json['kpi_indicators'] != null) {
      kpis =
          (json['kpi_indicators'] as List)
              .map((kpi) => Kpi.fromJson(kpi))
              .toList();
    }

    return Kra(
      id: json['id']?.toString() ?? '',
      kraName: json['kra_name'] ?? '',
      weightage: (json['weightage'] ?? 0).toDouble(),
      kpiIndicators: kpis,
      department: json['department'],
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'kra_name': kraName,
    'weightage': weightage,
    'kpi_indicators': kpiIndicators.map((k) => k.toJson()).toList(),
    'department': department,
  };
}

class Kpi {
  final String id;
  final String kpiName;
  final List<ScoreLabel> scoreLabels;

  Kpi({required this.id, required this.kpiName, required this.scoreLabels});

  factory Kpi.fromJson(Map<String, dynamic> json) {
    List<ScoreLabel> labels = [];
    if (json['score_labels'] != null) {
      labels =
          (json['score_labels'] as List)
              .map((label) => ScoreLabel.fromJson(label))
              .toList();
    }

    return Kpi(
      id: json['id']?.toString() ?? '',
      kpiName: json['kpi_name'] ?? '',
      scoreLabels: labels,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'kpi_name': kpiName,
    'score_labels': scoreLabels.map((s) => s.toJson()).toList(),
  };
}

class ScoreLabel {
  final String id;
  final String label;
  final double score;

  ScoreLabel({required this.id, required this.label, required this.score});

  factory ScoreLabel.fromJson(Map<String, dynamic> json) => ScoreLabel(
    id: json['id']?.toString() ?? '',
    label: json['label'] ?? '',
    score: (json['score'] ?? 0).toDouble(),
  );

  Map<String, dynamic> toJson() => {'id': id, 'label': label, 'score': score};
}

class CompletedTaskData {
  final String taskName;
  final DateTime date;
  final String taskId;
  final Map<String, dynamic>? timeDetails;
  final String description;
  final List<Map<String, dynamic>> kraDetails;
  final Map<String, dynamic>? completion;
  final String? taskTimeId;

  CompletedTaskData({
    required this.taskName,
    required this.date,
    required this.taskId,
    this.timeDetails,
    required this.description,
    required this.kraDetails,
    this.completion,
    this.taskTimeId,
  });

  factory CompletedTaskData.fromJson(Map<String, dynamic> json) =>
      CompletedTaskData(
        taskName: json['taskName'] ?? '',
        date: DateTime.tryParse(json['date'] ?? '') ?? DateTime.now(),
        taskId: json['taskId'] ?? '',
        timeDetails: json['time_details'],
        description: json['description'] ?? '',
        kraDetails: List<Map<String, dynamic>>.from(json['kra_details'] ?? []),
        completion: json['completion'],
        taskTimeId: json['task_time_id']?.toString(),
      );
}
