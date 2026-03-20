import 'package:flutter/foundation.dart';

class SupervisorRefreshNotifier extends ChangeNotifier {
  int _unitsRevision = 0;
  int _siteContextRevision = 0;

  int get unitsRevision => _unitsRevision;
  int get siteContextRevision => _siteContextRevision;

  void markUnitsChanged() {
    _unitsRevision += 1;
    notifyListeners();
  }

  void markSiteContextChanged() {
    _siteContextRevision += 1;
    notifyListeners();
  }
}
