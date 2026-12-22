enum WorkDatabaseMode { portable, windows, development, app }

typedef WorkDatabaseInfo = ({
  String path,
  WorkDatabaseMode mode,
  int words,
  int relations,
});
