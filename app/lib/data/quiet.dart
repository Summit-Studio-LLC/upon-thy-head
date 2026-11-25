import 'package:sqlite3/sqlite3.dart';

import 'store.dart';

/// What went wrong, for the log, without anything it carries (rule 2: nothing of a blessing in
/// logs). A store error repeats the statement's bound values (titles, names, words), and a
/// platform or format error can quote what it was given, so only the kind of error is told.
String quiet(Object e) => switch (e) {
      SqliteException() => 'SqliteException ${e.extendedResultCode}',
      StoreFailure() => '$e',
      _ => '${e.runtimeType}',
    };
