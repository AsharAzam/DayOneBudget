class ScheduledPurchase {
  const ScheduledPurchase({
    required this.id,
    required this.name,
    required this.estimatedAmount,
    required this.plannedDate,
    required this.note,
  });

  final String id;
  final String name;
  final double estimatedAmount;
  final DateTime plannedDate;
  final String note;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'estimatedAmount': estimatedAmount,
        'plannedDate': plannedDate.toIso8601String(),
        'note': note,
      };

  factory ScheduledPurchase.fromJson(Map<String, dynamic> json) {
    return ScheduledPurchase(
      id: json['id'] as String,
      name: json['name'] as String,
      estimatedAmount: (json['estimatedAmount'] as num).toDouble(),
      plannedDate: DateTime.parse(json['plannedDate'] as String),
      note: json['note'] as String? ?? '',
    );
  }
}
