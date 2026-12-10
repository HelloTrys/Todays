import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:todays/core/constants/moods.dart';
import 'package:todays/core/utils/date_utils.dart';

part 'app_database.g.dart';

/// Drift 表定义（需求文档 §十）。共 11 张表。
///
/// 注意：`app_database.g.dart` 由 `dart run build_runner build` 生成，
/// 需在 Flutter/Dart SDK 可用后执行。未生成前本文件无法编译通过，
/// 这是已知待办（PLAN.md §6），不是已完成状态。

class DiaryEntries extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get content => text().withDefault(const Constant(''))();
  DateTimeColumn get entryDate => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  List<Set<Column>> get uniqueKeys => [];
}

class DailyMoods extends Table {
  IntColumn get id => integer().autoIncrement()();
  // 每天只一个主要心情：date 唯一。
  DateTimeColumn get date => dateTime().unique()();
  TextColumn get moodTypeId => text()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get updatedAt => dateTime()();
}

class MoodTypes extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get colorValue => integer()();
  TextColumn get iconName => text()();
  BoolColumn get isCustom => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

class DiaryTags extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().unique()();
  DateTimeColumn get createdAt => dateTime()();
}

class DiaryEntryTags extends Table {
  IntColumn get entryId =>
      integer().references(DiaryEntries, #id, onDelete: KeyAction.cascade)();
  IntColumn get tagId =>
      integer().references(DiaryTags, #id, onDelete: KeyAction.cascade)();

  @override
  Set<Column> get primaryKey => {entryId, tagId};
}

class DiaryImages extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get entryId =>
      integer().references(DiaryEntries, #id, onDelete: KeyAction.cascade)();
  TextColumn get path => text()();
  DateTimeColumn get createdAt => dateTime()();
}

class AppSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

class PluginRegistry extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get version => text()();
  TextColumn get author => text().withDefault(const Constant(''))();
  TextColumn get description => text().withDefault(const Constant(''))();
  TextColumn get entryPath => text()();
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();
  DateTimeColumn get installedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class PluginPermissions extends Table {
  TextColumn get pluginId =>
      text().references(PluginRegistry, #id, onDelete: KeyAction.cascade)();
  TextColumn get permission => text()();
  BoolColumn get granted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {pluginId, permission};
}

class PluginStorage extends Table {
  TextColumn get pluginId =>
      text().references(PluginRegistry, #id, onDelete: KeyAction.cascade)();
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {pluginId, key};
}

class TimeCapsules extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get title => text().withDefault(const Constant(''))();
  TextColumn get content => text()();
  DateTimeColumn get openDate => dateTime()();
  DateTimeColumn get createdAt => dateTime()();
  BoolColumn get isOpened => boolean().withDefault(const Constant(false))();
}

@DriftDatabase(
  tables: [
    DiaryEntries,
    DailyMoods,
    MoodTypes,
    DiaryTags,
    DiaryEntryTags,
    DiaryImages,
    AppSettings,
    PluginRegistry,
    PluginPermissions,
    PluginStorage,
    TimeCapsules,
  ],
  daos: [DiaryDao, MoodDao, TagDao, SettingsDao, PluginDao, CapsuleDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  /// 测试用：传入内存数据库。
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          // 预置 8 种心情与 7 个默认标签。
          for (final mood in Moods.presets) {
            await into(moodTypes).insert(
              MoodTypesCompanion.insert(
                id: mood.id,
                name: mood.name,
                colorValue: mood.color.value,
                iconName: mood.icon.codePoint.toString(),
                isCustom: const Value(false),
              ),
              mode: InsertMode.insertOrIgnore,
            );
          }
          for (final name in DefaultTags.names) {
            await into(diaryTags).insert(
              DiaryTagsCompanion.insert(name: name, createdAt: DateTime.now()),
              mode: InsertMode.insertOrIgnore,
            );
          }
        },
        onUpgrade: (m, from, to) async {
          // v1 为首个版本；后续版本在此按 from 分支写迁移。
        },
        beforeOpen: (details) async {
          // 外键约束开启，保证关联删除一致性。
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  static QueryExecutor _openConnection() {
    return driftDatabase(name: 'todays');
  }
}

/// 日记 DAO：日记 + 标签关联 + 图片的读写，写操作走事务。
@DriftAccessor(tables: [DiaryEntries, DiaryTags, DiaryEntryTags, DiaryImages])
class DiaryDao extends DatabaseAccessor<AppDatabase> with _$DiaryDaoMixin {
  DiaryDao(super.db);

  Future<List<DiaryEntry>> entriesByDate(DateTime date) {
    final day = DateUtils2.dayOnly(date);
    final next = day.add(const Duration(days: 1));
    return (select(diaryEntries)
          ..where((t) =>
              t.entryDate.isBiggerOrEqualValue(day) &
              t.entryDate.isSmallerThanValue(next))
          ..orderBy([(t) => OrderingTerm(expression: t.createdAt)]))
        .get();
  }

  Future<List<DiaryEntry>> entriesInRange(DateTime start, DateTime end) {
    final s = DateUtils2.dayOnly(start);
    final e = DateUtils2.dayOnly(end).add(const Duration(days: 1));
    return (select(diaryEntries)
          ..where((t) =>
              t.entryDate.isBiggerOrEqualValue(s) &
              t.entryDate.isSmallerThanValue(e))
          ..orderBy([(t) => OrderingTerm(expression: t.entryDate)]))
        .get();
  }

  Future<List<DiaryEntry>> search(String keyword) {
    final like = '%$keyword%';
    return (select(diaryEntries)
          ..where((t) => t.title.like(like) | t.content.like(like))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.entryDate, mode: OrderingMode.desc)
          ]))
        .get();
  }

  Future<int> insertEntry(DiaryEntriesCompanion entry) =>
      into(diaryEntries).insert(entry);

  Future<void> updateEntry(DiaryEntriesCompanion entry) =>
      update(diaryEntries).replace(entry);

  Future<void> deleteEntry(int id) =>
      (delete(diaryEntries)..where((t) => t.id.equals(id))).go();

  Future<void> deleteEntriesByDate(DateTime date) {
    final day = DateUtils2.dayOnly(date);
    final next = day.add(const Duration(days: 1));
    return (delete(diaryEntries)
          ..where((t) =>
              t.entryDate.isBiggerOrEqualValue(day) &
              t.entryDate.isSmallerThanValue(next)))
        .go();
  }

  Future<int> countEntries() async {
    final row = await customSelect(
      'SELECT COUNT(*) AS c FROM diary_entries',
      readsFrom: {diaryEntries},
    ).getSingle();
    return row.read<int>('c');
  }

  Future<List<DiaryEntryTag>> tagsOfEntry(int entryId) =>
      (select(diaryEntryTags)..where((t) => t.entryId.equals(entryId))).get();

  Future<List<DiaryTag>> allTags() => select(diaryTags).get();

  Future<int> insertTagIfAbsent(String name) async {
    final existing = await (select(diaryTags)
          ..where((t) => t.name.equals(name)))
        .getSingleOrNull();
    if (existing != null) return existing.id;
    return into(diaryTags).insert(
      DiaryTagsCompanion.insert(name: name, createdAt: DateTime.now()),
    );
  }

  Future<void> setEntryTags(int entryId, List<int> tagIds) async {
    await transaction(() async {
      await (delete(diaryEntryTags)..where((t) => t.entryId.equals(entryId)))
          .go();
      for (final tagId in tagIds) {
        await into(diaryEntryTags).insert(
          DiaryEntryTagsCompanion.insert(entryId: entryId, tagId: tagId),
        );
      }
    });
  }

  Future<List<DiaryImage>> imagesOfEntry(int entryId) =>
      (select(diaryImages)..where((t) => t.entryId.equals(entryId))).get();

  Future<void> setEntryImages(int entryId, List<String> paths) async {
    await transaction(() async {
      await (delete(diaryImages)..where((t) => t.entryId.equals(entryId))).go();
      for (final path in paths) {
        await into(diaryImages).insert(
          DiaryImagesCompanion.insert(
              entryId: entryId, path: path, createdAt: DateTime.now()),
        );
      }
    });
  }
}

/// 心情 DAO。
@DriftAccessor(tables: [DailyMoods, MoodTypes])
class MoodDao extends DatabaseAccessor<AppDatabase> with _$MoodDaoMixin {
  MoodDao(super.db);

  Future<DailyMood?> moodByDate(DateTime date) {
    final day = DateUtils2.dayOnly(date);
    return (select(dailyMoods)..where((t) => t.date.equals(day)))
        .getSingleOrNull();
  }

  Future<List<DailyMood>> moodsInRange(DateTime start, DateTime end) {
    final s = DateUtils2.dayOnly(start);
    final e = DateUtils2.dayOnly(end);
    return (select(dailyMoods)
          ..where((t) =>
              t.date.isBiggerOrEqualValue(s) &
              t.date.isSmallerThanValue(e.add(const Duration(days: 1))))
          ..orderBy([(t) => OrderingTerm(expression: t.date)]))
        .get();
  }

  /// 一天只一个主心情：按 date 唯一键做 upsert。
  ///
  /// 注意：不能用 insertOnConflictUpdate——它生成的 ON CONFLICT 只针对主键
  /// id，而 DailyMoods 的唯一约束在 date 列上；同一天第二次写入会报
  /// UNIQUE constraint failed: daily_moods.date。编辑器保存第二篇日记时
  /// 会复写当天心情，正好撞上这个问题（见 test/same_day_diary_test.dart）。
  Future<void> upsertMood(DailyMoodsCompanion mood) =>
      into(dailyMoods).insert(
        mood,
        onConflict: DoUpdate(
          (_) => DailyMoodsCompanion(
            moodTypeId: mood.moodTypeId,
            note: mood.note,
            updatedAt: mood.updatedAt,
          ),
          target: [dailyMoods.date],
        ),
      );

  Future<void> deleteMood(DateTime date) => (delete(dailyMoods)
        ..where((t) => t.date.equals(DateUtils2.dayOnly(date))))
      .go();

  Future<List<MoodType>> allMoodTypes() => select(moodTypes).get();

  Future<void> insertMoodType(MoodTypesCompanion type) =>
      into(moodTypes).insert(type, mode: InsertMode.insertOrIgnore);

  Future<void> deleteMoodType(String id) =>
      (delete(moodTypes)..where((t) => t.id.equals(id))).go();
}

/// 标签 DAO（重命名 / 删除）。
@DriftAccessor(tables: [DiaryTags])
class TagDao extends DatabaseAccessor<AppDatabase> with _$TagDaoMixin {
  TagDao(super.db);

  Future<void> renameTag(int id, String newName) =>
      (update(diaryTags)..where((t) => t.id.equals(id)))
          .write(DiaryTagsCompanion(name: Value(newName)));

  Future<void> deleteTag(int id) =>
      (delete(diaryTags)..where((t) => t.id.equals(id))).go();
}

/// 设置 DAO。
@DriftAccessor(tables: [AppSettings])
class SettingsDao extends DatabaseAccessor<AppDatabase>
    with _$SettingsDaoMixin {
  SettingsDao(super.db);

  Future<String?> getValue(String key) async {
    final row = await (select(appSettings)..where((t) => t.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> setValue(String key, String value) =>
      into(appSettings).insertOnConflictUpdate(
          AppSettingsCompanion.insert(key: key, value: value));

  Future<void> deleteValue(String key) =>
      (delete(appSettings)..where((t) => t.key.equals(key))).go();
}

/// 插件 DAO。
@DriftAccessor(tables: [PluginRegistry, PluginPermissions, PluginStorage])
class PluginDao extends DatabaseAccessor<AppDatabase> with _$PluginDaoMixin {
  PluginDao(super.db);

  Future<List<PluginRegistryData>> allPlugins() => select(pluginRegistry).get();

  Future<PluginRegistryData?> pluginById(String id) =>
      (select(pluginRegistry)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<void> upsertPlugin(PluginRegistryCompanion plugin) =>
      into(pluginRegistry).insertOnConflictUpdate(plugin);

  Future<void> deletePlugin(String id) =>
      (delete(pluginRegistry)..where((t) => t.id.equals(id))).go();

  Future<void> setPluginEnabled(String id, bool enabled) =>
      (update(pluginRegistry)..where((t) => t.id.equals(id)))
          .write(PluginRegistryCompanion(enabled: Value(enabled)));

  Future<List<PluginPermission>> permissionsOf(String pluginId) =>
      (select(pluginPermissions)..where((t) => t.pluginId.equals(pluginId)))
          .get();

  Future<void> setPermission(
          String pluginId, String permission, bool granted) =>
      into(pluginPermissions).insertOnConflictUpdate(
        PluginPermissionsCompanion.insert(
          pluginId: pluginId,
          permission: permission,
          granted: Value(granted),
        ),
      );

  Future<String?> storageGet(String pluginId, String key) async {
    final row = await (select(pluginStorage)
          ..where((t) => t.pluginId.equals(pluginId) & t.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> storageSet(String pluginId, String key, String value) =>
      into(pluginStorage).insertOnConflictUpdate(
        PluginStorageCompanion.insert(
            pluginId: pluginId, key: key, value: value),
      );

  Future<void> clearPluginStorage(String pluginId) =>
      (delete(pluginStorage)..where((t) => t.pluginId.equals(pluginId))).go();
}

/// 时光胶囊 DAO。
@DriftAccessor(tables: [TimeCapsules])
class CapsuleDao extends DatabaseAccessor<AppDatabase> with _$CapsuleDaoMixin {
  CapsuleDao(super.db);

  Future<List<TimeCapsule>> allCapsules() => (select(timeCapsules)
        ..orderBy([
          (t) => OrderingTerm(expression: t.openDate),
        ]))
      .get();

  Future<int> insertCapsule(TimeCapsulesCompanion capsule) =>
      into(timeCapsules).insert(capsule);

  Future<void> markOpened(int id) =>
      (update(timeCapsules)..where((t) => t.id.equals(id)))
          .write(const TimeCapsulesCompanion(isOpened: Value(true)));

  Future<void> deleteCapsule(int id) =>
      (delete(timeCapsules)..where((t) => t.id.equals(id))).go();
}
