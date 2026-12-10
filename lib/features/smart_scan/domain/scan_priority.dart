import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';

/// The three priorities a household member can choose after a scan.
abstract final class ScanPriorities {
  static const choices = <RequestPriority>[
    RequestPriority.urgent,
    RequestPriority.normal,
    RequestPriority.low,
  ];

  static RequestPriority normalize(RequestPriority priority) {
    return switch (priority) {
      RequestPriority.high || RequestPriority.urgent => RequestPriority.urgent,
      RequestPriority.normal => RequestPriority.normal,
      RequestPriority.low => RequestPriority.low,
    };
  }

  static RequestPriority fromJson(Object? json) {
    final raw = (json ?? '').toString().trim();
    if (raw == 'canWait') return RequestPriority.low;
    if (raw.isEmpty) return RequestPriority.normal;
    try {
      return normalize(RequestPriority.fromJson(raw));
    } on FormatException {
      return RequestPriority.normal;
    }
  }
}
