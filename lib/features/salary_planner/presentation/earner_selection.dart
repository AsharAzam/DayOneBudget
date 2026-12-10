import 'package:flutter_riverpod/flutter_riverpod.dart';

class SelectedEarner extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String? memberId) => state = memberId;
}

final selectedEarnerProvider =
    NotifierProvider<SelectedEarner, String?>(SelectedEarner.new);
