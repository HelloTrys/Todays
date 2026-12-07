// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $DiaryEntriesTable extends DiaryEntries
    with TableInfo<$DiaryEntriesTable, DiaryEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DiaryEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
      'title', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _contentMeta =
      const VerificationMeta('content');
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
      'content', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _entryDateMeta =
      const VerificationMeta('entryDate');
  @override
  late final GeneratedColumn<DateTime> entryDate = GeneratedColumn<DateTime>(
      'entry_date', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns =>
      [id, title, content, entryDate, createdAt, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'diary_entries';
  @override
  VerificationContext validateIntegrity(Insertable<DiaryEntry> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('title')) {
      context.handle(
          _titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    }
    if (data.containsKey('content')) {
      context.handle(_contentMeta,
          content.isAcceptableOrUnknown(data['content']!, _contentMeta));
    }
    if (data.containsKey('entry_date')) {
      context.handle(_entryDateMeta,
          entryDate.isAcceptableOrUnknown(data['entry_date']!, _entryDateMeta));
    } else if (isInserting) {
      context.missing(_entryDateMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DiaryEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DiaryEntry(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      title: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      content: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}content'])!,
      entryDate: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}entry_date'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
    );
  }

  @override
  $DiaryEntriesTable createAlias(String alias) {
    return $DiaryEntriesTable(attachedDatabase, alias);
  }
}

class DiaryEntry extends DataClass implements Insertable<DiaryEntry> {
  final int id;
  final String title;
  final String content;
  final DateTime entryDate;
  final DateTime createdAt;
  final DateTime updatedAt;
  const DiaryEntry(
      {required this.id,
      required this.title,
      required this.content,
      required this.entryDate,
      required this.createdAt,
      required this.updatedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['title'] = Variable<String>(title);
    map['content'] = Variable<String>(content);
    map['entry_date'] = Variable<DateTime>(entryDate);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  DiaryEntriesCompanion toCompanion(bool nullToAbsent) {
    return DiaryEntriesCompanion(
      id: Value(id),
      title: Value(title),
      content: Value(content),
      entryDate: Value(entryDate),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory DiaryEntry.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DiaryEntry(
      id: serializer.fromJson<int>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      content: serializer.fromJson<String>(json['content']),
      entryDate: serializer.fromJson<DateTime>(json['entryDate']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'title': serializer.toJson<String>(title),
      'content': serializer.toJson<String>(content),
      'entryDate': serializer.toJson<DateTime>(entryDate),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  DiaryEntry copyWith(
          {int? id,
          String? title,
          String? content,
          DateTime? entryDate,
          DateTime? createdAt,
          DateTime? updatedAt}) =>
      DiaryEntry(
        id: id ?? this.id,
        title: title ?? this.title,
        content: content ?? this.content,
        entryDate: entryDate ?? this.entryDate,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
  DiaryEntry copyWithCompanion(DiaryEntriesCompanion data) {
    return DiaryEntry(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      content: data.content.present ? data.content.value : this.content,
      entryDate: data.entryDate.present ? data.entryDate.value : this.entryDate,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DiaryEntry(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('content: $content, ')
          ..write('entryDate: $entryDate, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, title, content, entryDate, createdAt, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DiaryEntry &&
          other.id == this.id &&
          other.title == this.title &&
          other.content == this.content &&
          other.entryDate == this.entryDate &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class DiaryEntriesCompanion extends UpdateCompanion<DiaryEntry> {
  final Value<int> id;
  final Value<String> title;
  final Value<String> content;
  final Value<DateTime> entryDate;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const DiaryEntriesCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.content = const Value.absent(),
    this.entryDate = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  DiaryEntriesCompanion.insert({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.content = const Value.absent(),
    required DateTime entryDate,
    required DateTime createdAt,
    required DateTime updatedAt,
  })  : entryDate = Value(entryDate),
        createdAt = Value(createdAt),
        updatedAt = Value(updatedAt);
  static Insertable<DiaryEntry> custom({
    Expression<int>? id,
    Expression<String>? title,
    Expression<String>? content,
    Expression<DateTime>? entryDate,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (content != null) 'content': content,
      if (entryDate != null) 'entry_date': entryDate,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  DiaryEntriesCompanion copyWith(
      {Value<int>? id,
      Value<String>? title,
      Value<String>? content,
      Value<DateTime>? entryDate,
      Value<DateTime>? createdAt,
      Value<DateTime>? updatedAt}) {
    return DiaryEntriesCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      entryDate: entryDate ?? this.entryDate,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (entryDate.present) {
      map['entry_date'] = Variable<DateTime>(entryDate.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DiaryEntriesCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('content: $content, ')
          ..write('entryDate: $entryDate, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $DailyMoodsTable extends DailyMoods
    with TableInfo<$DailyMoodsTable, DailyMood> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DailyMoodsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _dateMeta = const VerificationMeta('date');
  @override
  late final GeneratedColumn<DateTime> date = GeneratedColumn<DateTime>(
      'date', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'));
  static const VerificationMeta _moodTypeIdMeta =
      const VerificationMeta('moodTypeId');
  @override
  late final GeneratedColumn<String> moodTypeId = GeneratedColumn<String>(
      'mood_type_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
      'note', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [id, date, moodTypeId, note, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'daily_moods';
  @override
  VerificationContext validateIntegrity(Insertable<DailyMood> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('date')) {
      context.handle(
          _dateMeta, date.isAcceptableOrUnknown(data['date']!, _dateMeta));
    } else if (isInserting) {
      context.missing(_dateMeta);
    }
    if (data.containsKey('mood_type_id')) {
      context.handle(
          _moodTypeIdMeta,
          moodTypeId.isAcceptableOrUnknown(
              data['mood_type_id']!, _moodTypeIdMeta));
    } else if (isInserting) {
      context.missing(_moodTypeIdMeta);
    }
    if (data.containsKey('note')) {
      context.handle(
          _noteMeta, note.isAcceptableOrUnknown(data['note']!, _noteMeta));
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DailyMood map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DailyMood(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      date: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}date'])!,
      moodTypeId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}mood_type_id'])!,
      note: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}note']),
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
    );
  }

  @override
  $DailyMoodsTable createAlias(String alias) {
    return $DailyMoodsTable(attachedDatabase, alias);
  }
}

class DailyMood extends DataClass implements Insertable<DailyMood> {
  final int id;
  final DateTime date;
  final String moodTypeId;
  final String? note;
  final DateTime updatedAt;
  const DailyMood(
      {required this.id,
      required this.date,
      required this.moodTypeId,
      this.note,
      required this.updatedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['date'] = Variable<DateTime>(date);
    map['mood_type_id'] = Variable<String>(moodTypeId);
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  DailyMoodsCompanion toCompanion(bool nullToAbsent) {
    return DailyMoodsCompanion(
      id: Value(id),
      date: Value(date),
      moodTypeId: Value(moodTypeId),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
      updatedAt: Value(updatedAt),
    );
  }

  factory DailyMood.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DailyMood(
      id: serializer.fromJson<int>(json['id']),
      date: serializer.fromJson<DateTime>(json['date']),
      moodTypeId: serializer.fromJson<String>(json['moodTypeId']),
      note: serializer.fromJson<String?>(json['note']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'date': serializer.toJson<DateTime>(date),
      'moodTypeId': serializer.toJson<String>(moodTypeId),
      'note': serializer.toJson<String?>(note),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  DailyMood copyWith(
          {int? id,
          DateTime? date,
          String? moodTypeId,
          Value<String?> note = const Value.absent(),
          DateTime? updatedAt}) =>
      DailyMood(
        id: id ?? this.id,
        date: date ?? this.date,
        moodTypeId: moodTypeId ?? this.moodTypeId,
        note: note.present ? note.value : this.note,
        updatedAt: updatedAt ?? this.updatedAt,
      );
  DailyMood copyWithCompanion(DailyMoodsCompanion data) {
    return DailyMood(
      id: data.id.present ? data.id.value : this.id,
      date: data.date.present ? data.date.value : this.date,
      moodTypeId:
          data.moodTypeId.present ? data.moodTypeId.value : this.moodTypeId,
      note: data.note.present ? data.note.value : this.note,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DailyMood(')
          ..write('id: $id, ')
          ..write('date: $date, ')
          ..write('moodTypeId: $moodTypeId, ')
          ..write('note: $note, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, date, moodTypeId, note, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DailyMood &&
          other.id == this.id &&
          other.date == this.date &&
          other.moodTypeId == this.moodTypeId &&
          other.note == this.note &&
          other.updatedAt == this.updatedAt);
}

class DailyMoodsCompanion extends UpdateCompanion<DailyMood> {
  final Value<int> id;
  final Value<DateTime> date;
  final Value<String> moodTypeId;
  final Value<String?> note;
  final Value<DateTime> updatedAt;
  const DailyMoodsCompanion({
    this.id = const Value.absent(),
    this.date = const Value.absent(),
    this.moodTypeId = const Value.absent(),
    this.note = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  DailyMoodsCompanion.insert({
    this.id = const Value.absent(),
    required DateTime date,
    required String moodTypeId,
    this.note = const Value.absent(),
    required DateTime updatedAt,
  })  : date = Value(date),
        moodTypeId = Value(moodTypeId),
        updatedAt = Value(updatedAt);
  static Insertable<DailyMood> custom({
    Expression<int>? id,
    Expression<DateTime>? date,
    Expression<String>? moodTypeId,
    Expression<String>? note,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (date != null) 'date': date,
      if (moodTypeId != null) 'mood_type_id': moodTypeId,
      if (note != null) 'note': note,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  DailyMoodsCompanion copyWith(
      {Value<int>? id,
      Value<DateTime>? date,
      Value<String>? moodTypeId,
      Value<String?>? note,
      Value<DateTime>? updatedAt}) {
    return DailyMoodsCompanion(
      id: id ?? this.id,
      date: date ?? this.date,
      moodTypeId: moodTypeId ?? this.moodTypeId,
      note: note ?? this.note,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (date.present) {
      map['date'] = Variable<DateTime>(date.value);
    }
    if (moodTypeId.present) {
      map['mood_type_id'] = Variable<String>(moodTypeId.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DailyMoodsCompanion(')
          ..write('id: $id, ')
          ..write('date: $date, ')
          ..write('moodTypeId: $moodTypeId, ')
          ..write('note: $note, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $MoodTypesTable extends MoodTypes
    with TableInfo<$MoodTypesTable, MoodType> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MoodTypesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
      'name', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _colorValueMeta =
      const VerificationMeta('colorValue');
  @override
  late final GeneratedColumn<int> colorValue = GeneratedColumn<int>(
      'color_value', aliasedName, false,
      type: DriftSqlType.int, requiredDuringInsert: true);
  static const VerificationMeta _iconNameMeta =
      const VerificationMeta('iconName');
  @override
  late final GeneratedColumn<String> iconName = GeneratedColumn<String>(
      'icon_name', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _isCustomMeta =
      const VerificationMeta('isCustom');
  @override
  late final GeneratedColumn<bool> isCustom = GeneratedColumn<bool>(
      'is_custom', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("is_custom" IN (0, 1))'),
      defaultValue: const Constant(false));
  @override
  List<GeneratedColumn> get $columns =>
      [id, name, colorValue, iconName, isCustom];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'mood_types';
  @override
  VerificationContext validateIntegrity(Insertable<MoodType> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
          _nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('color_value')) {
      context.handle(
          _colorValueMeta,
          colorValue.isAcceptableOrUnknown(
              data['color_value']!, _colorValueMeta));
    } else if (isInserting) {
      context.missing(_colorValueMeta);
    }
    if (data.containsKey('icon_name')) {
      context.handle(_iconNameMeta,
          iconName.isAcceptableOrUnknown(data['icon_name']!, _iconNameMeta));
    } else if (isInserting) {
      context.missing(_iconNameMeta);
    }
    if (data.containsKey('is_custom')) {
      context.handle(_isCustomMeta,
          isCustom.isAcceptableOrUnknown(data['is_custom']!, _isCustomMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  MoodType map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return MoodType(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      name: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      colorValue: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}color_value'])!,
      iconName: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}icon_name'])!,
      isCustom: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}is_custom'])!,
    );
  }

  @override
  $MoodTypesTable createAlias(String alias) {
    return $MoodTypesTable(attachedDatabase, alias);
  }
}

class MoodType extends DataClass implements Insertable<MoodType> {
  final String id;
  final String name;
  final int colorValue;
  final String iconName;
  final bool isCustom;
  const MoodType(
      {required this.id,
      required this.name,
      required this.colorValue,
      required this.iconName,
      required this.isCustom});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['color_value'] = Variable<int>(colorValue);
    map['icon_name'] = Variable<String>(iconName);
    map['is_custom'] = Variable<bool>(isCustom);
    return map;
  }

  MoodTypesCompanion toCompanion(bool nullToAbsent) {
    return MoodTypesCompanion(
      id: Value(id),
      name: Value(name),
      colorValue: Value(colorValue),
      iconName: Value(iconName),
      isCustom: Value(isCustom),
    );
  }

  factory MoodType.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return MoodType(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      colorValue: serializer.fromJson<int>(json['colorValue']),
      iconName: serializer.fromJson<String>(json['iconName']),
      isCustom: serializer.fromJson<bool>(json['isCustom']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'colorValue': serializer.toJson<int>(colorValue),
      'iconName': serializer.toJson<String>(iconName),
      'isCustom': serializer.toJson<bool>(isCustom),
    };
  }

  MoodType copyWith(
          {String? id,
          String? name,
          int? colorValue,
          String? iconName,
          bool? isCustom}) =>
      MoodType(
        id: id ?? this.id,
        name: name ?? this.name,
        colorValue: colorValue ?? this.colorValue,
        iconName: iconName ?? this.iconName,
        isCustom: isCustom ?? this.isCustom,
      );
  MoodType copyWithCompanion(MoodTypesCompanion data) {
    return MoodType(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      colorValue:
          data.colorValue.present ? data.colorValue.value : this.colorValue,
      iconName: data.iconName.present ? data.iconName.value : this.iconName,
      isCustom: data.isCustom.present ? data.isCustom.value : this.isCustom,
    );
  }

  @override
  String toString() {
    return (StringBuffer('MoodType(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('colorValue: $colorValue, ')
          ..write('iconName: $iconName, ')
          ..write('isCustom: $isCustom')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, colorValue, iconName, isCustom);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is MoodType &&
          other.id == this.id &&
          other.name == this.name &&
          other.colorValue == this.colorValue &&
          other.iconName == this.iconName &&
          other.isCustom == this.isCustom);
}

class MoodTypesCompanion extends UpdateCompanion<MoodType> {
  final Value<String> id;
  final Value<String> name;
  final Value<int> colorValue;
  final Value<String> iconName;
  final Value<bool> isCustom;
  final Value<int> rowid;
  const MoodTypesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.colorValue = const Value.absent(),
    this.iconName = const Value.absent(),
    this.isCustom = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  MoodTypesCompanion.insert({
    required String id,
    required String name,
    required int colorValue,
    required String iconName,
    this.isCustom = const Value.absent(),
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        name = Value(name),
        colorValue = Value(colorValue),
        iconName = Value(iconName);
  static Insertable<MoodType> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<int>? colorValue,
    Expression<String>? iconName,
    Expression<bool>? isCustom,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (colorValue != null) 'color_value': colorValue,
      if (iconName != null) 'icon_name': iconName,
      if (isCustom != null) 'is_custom': isCustom,
      if (rowid != null) 'rowid': rowid,
    });
  }

  MoodTypesCompanion copyWith(
      {Value<String>? id,
      Value<String>? name,
      Value<int>? colorValue,
      Value<String>? iconName,
      Value<bool>? isCustom,
      Value<int>? rowid}) {
    return MoodTypesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      colorValue: colorValue ?? this.colorValue,
      iconName: iconName ?? this.iconName,
      isCustom: isCustom ?? this.isCustom,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (colorValue.present) {
      map['color_value'] = Variable<int>(colorValue.value);
    }
    if (iconName.present) {
      map['icon_name'] = Variable<String>(iconName.value);
    }
    if (isCustom.present) {
      map['is_custom'] = Variable<bool>(isCustom.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MoodTypesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('colorValue: $colorValue, ')
          ..write('iconName: $iconName, ')
          ..write('isCustom: $isCustom, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DiaryTagsTable extends DiaryTags
    with TableInfo<$DiaryTagsTable, DiaryTag> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DiaryTagsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
      'name', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'));
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [id, name, createdAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'diary_tags';
  @override
  VerificationContext validateIntegrity(Insertable<DiaryTag> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
          _nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DiaryTag map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DiaryTag(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      name: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
    );
  }

  @override
  $DiaryTagsTable createAlias(String alias) {
    return $DiaryTagsTable(attachedDatabase, alias);
  }
}

class DiaryTag extends DataClass implements Insertable<DiaryTag> {
  final int id;
  final String name;
  final DateTime createdAt;
  const DiaryTag(
      {required this.id, required this.name, required this.createdAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  DiaryTagsCompanion toCompanion(bool nullToAbsent) {
    return DiaryTagsCompanion(
      id: Value(id),
      name: Value(name),
      createdAt: Value(createdAt),
    );
  }

  factory DiaryTag.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DiaryTag(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  DiaryTag copyWith({int? id, String? name, DateTime? createdAt}) => DiaryTag(
        id: id ?? this.id,
        name: name ?? this.name,
        createdAt: createdAt ?? this.createdAt,
      );
  DiaryTag copyWithCompanion(DiaryTagsCompanion data) {
    return DiaryTag(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DiaryTag(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DiaryTag &&
          other.id == this.id &&
          other.name == this.name &&
          other.createdAt == this.createdAt);
}

class DiaryTagsCompanion extends UpdateCompanion<DiaryTag> {
  final Value<int> id;
  final Value<String> name;
  final Value<DateTime> createdAt;
  const DiaryTagsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.createdAt = const Value.absent(),
  });
  DiaryTagsCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    required DateTime createdAt,
  })  : name = Value(name),
        createdAt = Value(createdAt);
  static Insertable<DiaryTag> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<DateTime>? createdAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (createdAt != null) 'created_at': createdAt,
    });
  }

  DiaryTagsCompanion copyWith(
      {Value<int>? id, Value<String>? name, Value<DateTime>? createdAt}) {
    return DiaryTagsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DiaryTagsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }
}

class $DiaryEntryTagsTable extends DiaryEntryTags
    with TableInfo<$DiaryEntryTagsTable, DiaryEntryTag> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DiaryEntryTagsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _entryIdMeta =
      const VerificationMeta('entryId');
  @override
  late final GeneratedColumn<int> entryId = GeneratedColumn<int>(
      'entry_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES diary_entries (id) ON DELETE CASCADE'));
  static const VerificationMeta _tagIdMeta = const VerificationMeta('tagId');
  @override
  late final GeneratedColumn<int> tagId = GeneratedColumn<int>(
      'tag_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES diary_tags (id) ON DELETE CASCADE'));
  @override
  List<GeneratedColumn> get $columns => [entryId, tagId];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'diary_entry_tags';
  @override
  VerificationContext validateIntegrity(Insertable<DiaryEntryTag> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('entry_id')) {
      context.handle(_entryIdMeta,
          entryId.isAcceptableOrUnknown(data['entry_id']!, _entryIdMeta));
    } else if (isInserting) {
      context.missing(_entryIdMeta);
    }
    if (data.containsKey('tag_id')) {
      context.handle(
          _tagIdMeta, tagId.isAcceptableOrUnknown(data['tag_id']!, _tagIdMeta));
    } else if (isInserting) {
      context.missing(_tagIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {entryId, tagId};
  @override
  DiaryEntryTag map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DiaryEntryTag(
      entryId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}entry_id'])!,
      tagId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}tag_id'])!,
    );
  }

  @override
  $DiaryEntryTagsTable createAlias(String alias) {
    return $DiaryEntryTagsTable(attachedDatabase, alias);
  }
}

class DiaryEntryTag extends DataClass implements Insertable<DiaryEntryTag> {
  final int entryId;
  final int tagId;
  const DiaryEntryTag({required this.entryId, required this.tagId});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['entry_id'] = Variable<int>(entryId);
    map['tag_id'] = Variable<int>(tagId);
    return map;
  }

  DiaryEntryTagsCompanion toCompanion(bool nullToAbsent) {
    return DiaryEntryTagsCompanion(
      entryId: Value(entryId),
      tagId: Value(tagId),
    );
  }

  factory DiaryEntryTag.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DiaryEntryTag(
      entryId: serializer.fromJson<int>(json['entryId']),
      tagId: serializer.fromJson<int>(json['tagId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'entryId': serializer.toJson<int>(entryId),
      'tagId': serializer.toJson<int>(tagId),
    };
  }

  DiaryEntryTag copyWith({int? entryId, int? tagId}) => DiaryEntryTag(
        entryId: entryId ?? this.entryId,
        tagId: tagId ?? this.tagId,
      );
  DiaryEntryTag copyWithCompanion(DiaryEntryTagsCompanion data) {
    return DiaryEntryTag(
      entryId: data.entryId.present ? data.entryId.value : this.entryId,
      tagId: data.tagId.present ? data.tagId.value : this.tagId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DiaryEntryTag(')
          ..write('entryId: $entryId, ')
          ..write('tagId: $tagId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(entryId, tagId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DiaryEntryTag &&
          other.entryId == this.entryId &&
          other.tagId == this.tagId);
}

class DiaryEntryTagsCompanion extends UpdateCompanion<DiaryEntryTag> {
  final Value<int> entryId;
  final Value<int> tagId;
  final Value<int> rowid;
  const DiaryEntryTagsCompanion({
    this.entryId = const Value.absent(),
    this.tagId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DiaryEntryTagsCompanion.insert({
    required int entryId,
    required int tagId,
    this.rowid = const Value.absent(),
  })  : entryId = Value(entryId),
        tagId = Value(tagId);
  static Insertable<DiaryEntryTag> custom({
    Expression<int>? entryId,
    Expression<int>? tagId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (entryId != null) 'entry_id': entryId,
      if (tagId != null) 'tag_id': tagId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DiaryEntryTagsCompanion copyWith(
      {Value<int>? entryId, Value<int>? tagId, Value<int>? rowid}) {
    return DiaryEntryTagsCompanion(
      entryId: entryId ?? this.entryId,
      tagId: tagId ?? this.tagId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (entryId.present) {
      map['entry_id'] = Variable<int>(entryId.value);
    }
    if (tagId.present) {
      map['tag_id'] = Variable<int>(tagId.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DiaryEntryTagsCompanion(')
          ..write('entryId: $entryId, ')
          ..write('tagId: $tagId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DiaryImagesTable extends DiaryImages
    with TableInfo<$DiaryImagesTable, DiaryImage> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DiaryImagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _entryIdMeta =
      const VerificationMeta('entryId');
  @override
  late final GeneratedColumn<int> entryId = GeneratedColumn<int>(
      'entry_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES diary_entries (id) ON DELETE CASCADE'));
  static const VerificationMeta _pathMeta = const VerificationMeta('path');
  @override
  late final GeneratedColumn<String> path = GeneratedColumn<String>(
      'path', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [id, entryId, path, createdAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'diary_images';
  @override
  VerificationContext validateIntegrity(Insertable<DiaryImage> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('entry_id')) {
      context.handle(_entryIdMeta,
          entryId.isAcceptableOrUnknown(data['entry_id']!, _entryIdMeta));
    } else if (isInserting) {
      context.missing(_entryIdMeta);
    }
    if (data.containsKey('path')) {
      context.handle(
          _pathMeta, path.isAcceptableOrUnknown(data['path']!, _pathMeta));
    } else if (isInserting) {
      context.missing(_pathMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  DiaryImage map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DiaryImage(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      entryId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}entry_id'])!,
      path: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}path'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
    );
  }

  @override
  $DiaryImagesTable createAlias(String alias) {
    return $DiaryImagesTable(attachedDatabase, alias);
  }
}

class DiaryImage extends DataClass implements Insertable<DiaryImage> {
  final int id;
  final int entryId;
  final String path;
  final DateTime createdAt;
  const DiaryImage(
      {required this.id,
      required this.entryId,
      required this.path,
      required this.createdAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['entry_id'] = Variable<int>(entryId);
    map['path'] = Variable<String>(path);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  DiaryImagesCompanion toCompanion(bool nullToAbsent) {
    return DiaryImagesCompanion(
      id: Value(id),
      entryId: Value(entryId),
      path: Value(path),
      createdAt: Value(createdAt),
    );
  }

  factory DiaryImage.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DiaryImage(
      id: serializer.fromJson<int>(json['id']),
      entryId: serializer.fromJson<int>(json['entryId']),
      path: serializer.fromJson<String>(json['path']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'entryId': serializer.toJson<int>(entryId),
      'path': serializer.toJson<String>(path),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  DiaryImage copyWith(
          {int? id, int? entryId, String? path, DateTime? createdAt}) =>
      DiaryImage(
        id: id ?? this.id,
        entryId: entryId ?? this.entryId,
        path: path ?? this.path,
        createdAt: createdAt ?? this.createdAt,
      );
  DiaryImage copyWithCompanion(DiaryImagesCompanion data) {
    return DiaryImage(
      id: data.id.present ? data.id.value : this.id,
      entryId: data.entryId.present ? data.entryId.value : this.entryId,
      path: data.path.present ? data.path.value : this.path,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DiaryImage(')
          ..write('id: $id, ')
          ..write('entryId: $entryId, ')
          ..write('path: $path, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, entryId, path, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DiaryImage &&
          other.id == this.id &&
          other.entryId == this.entryId &&
          other.path == this.path &&
          other.createdAt == this.createdAt);
}

class DiaryImagesCompanion extends UpdateCompanion<DiaryImage> {
  final Value<int> id;
  final Value<int> entryId;
  final Value<String> path;
  final Value<DateTime> createdAt;
  const DiaryImagesCompanion({
    this.id = const Value.absent(),
    this.entryId = const Value.absent(),
    this.path = const Value.absent(),
    this.createdAt = const Value.absent(),
  });
  DiaryImagesCompanion.insert({
    this.id = const Value.absent(),
    required int entryId,
    required String path,
    required DateTime createdAt,
  })  : entryId = Value(entryId),
        path = Value(path),
        createdAt = Value(createdAt);
  static Insertable<DiaryImage> custom({
    Expression<int>? id,
    Expression<int>? entryId,
    Expression<String>? path,
    Expression<DateTime>? createdAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (entryId != null) 'entry_id': entryId,
      if (path != null) 'path': path,
      if (createdAt != null) 'created_at': createdAt,
    });
  }

  DiaryImagesCompanion copyWith(
      {Value<int>? id,
      Value<int>? entryId,
      Value<String>? path,
      Value<DateTime>? createdAt}) {
    return DiaryImagesCompanion(
      id: id ?? this.id,
      entryId: entryId ?? this.entryId,
      path: path ?? this.path,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (entryId.present) {
      map['entry_id'] = Variable<int>(entryId.value);
    }
    if (path.present) {
      map['path'] = Variable<String>(path.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DiaryImagesCompanion(')
          ..write('id: $id, ')
          ..write('entryId: $entryId, ')
          ..write('path: $path, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }
}

class $AppSettingsTable extends AppSettings
    with TableInfo<$AppSettingsTable, AppSetting> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AppSettingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
      'key', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
      'value', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'app_settings';
  @override
  VerificationContext validateIntegrity(Insertable<AppSetting> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
          _keyMeta, key.isAcceptableOrUnknown(data['key']!, _keyMeta));
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
          _valueMeta, value.isAcceptableOrUnknown(data['value']!, _valueMeta));
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  AppSetting map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AppSetting(
      key: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}key'])!,
      value: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}value'])!,
    );
  }

  @override
  $AppSettingsTable createAlias(String alias) {
    return $AppSettingsTable(attachedDatabase, alias);
  }
}

class AppSetting extends DataClass implements Insertable<AppSetting> {
  final String key;
  final String value;
  const AppSetting({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  AppSettingsCompanion toCompanion(bool nullToAbsent) {
    return AppSettingsCompanion(
      key: Value(key),
      value: Value(value),
    );
  }

  factory AppSetting.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AppSetting(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  AppSetting copyWith({String? key, String? value}) => AppSetting(
        key: key ?? this.key,
        value: value ?? this.value,
      );
  AppSetting copyWithCompanion(AppSettingsCompanion data) {
    return AppSetting(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AppSetting(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppSetting &&
          other.key == this.key &&
          other.value == this.value);
}

class AppSettingsCompanion extends UpdateCompanion<AppSetting> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const AppSettingsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AppSettingsCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  })  : key = Value(key),
        value = Value(value);
  static Insertable<AppSetting> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AppSettingsCompanion copyWith(
      {Value<String>? key, Value<String>? value, Value<int>? rowid}) {
    return AppSettingsCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AppSettingsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PluginRegistryTable extends PluginRegistry
    with TableInfo<$PluginRegistryTable, PluginRegistryData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PluginRegistryTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
      'id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
      'name', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _versionMeta =
      const VerificationMeta('version');
  @override
  late final GeneratedColumn<String> version = GeneratedColumn<String>(
      'version', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _authorMeta = const VerificationMeta('author');
  @override
  late final GeneratedColumn<String> author = GeneratedColumn<String>(
      'author', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _descriptionMeta =
      const VerificationMeta('description');
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
      'description', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _entryPathMeta =
      const VerificationMeta('entryPath');
  @override
  late final GeneratedColumn<String> entryPath = GeneratedColumn<String>(
      'entry_path', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _enabledMeta =
      const VerificationMeta('enabled');
  @override
  late final GeneratedColumn<bool> enabled = GeneratedColumn<bool>(
      'enabled', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("enabled" IN (0, 1))'),
      defaultValue: const Constant(true));
  static const VerificationMeta _installedAtMeta =
      const VerificationMeta('installedAt');
  @override
  late final GeneratedColumn<DateTime> installedAt = GeneratedColumn<DateTime>(
      'installed_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns =>
      [id, name, version, author, description, entryPath, enabled, installedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'plugin_registry';
  @override
  VerificationContext validateIntegrity(Insertable<PluginRegistryData> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
          _nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('version')) {
      context.handle(_versionMeta,
          version.isAcceptableOrUnknown(data['version']!, _versionMeta));
    } else if (isInserting) {
      context.missing(_versionMeta);
    }
    if (data.containsKey('author')) {
      context.handle(_authorMeta,
          author.isAcceptableOrUnknown(data['author']!, _authorMeta));
    }
    if (data.containsKey('description')) {
      context.handle(
          _descriptionMeta,
          description.isAcceptableOrUnknown(
              data['description']!, _descriptionMeta));
    }
    if (data.containsKey('entry_path')) {
      context.handle(_entryPathMeta,
          entryPath.isAcceptableOrUnknown(data['entry_path']!, _entryPathMeta));
    } else if (isInserting) {
      context.missing(_entryPathMeta);
    }
    if (data.containsKey('enabled')) {
      context.handle(_enabledMeta,
          enabled.isAcceptableOrUnknown(data['enabled']!, _enabledMeta));
    }
    if (data.containsKey('installed_at')) {
      context.handle(
          _installedAtMeta,
          installedAt.isAcceptableOrUnknown(
              data['installed_at']!, _installedAtMeta));
    } else if (isInserting) {
      context.missing(_installedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PluginRegistryData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PluginRegistryData(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}id'])!,
      name: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      version: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}version'])!,
      author: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}author'])!,
      description: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}description'])!,
      entryPath: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}entry_path'])!,
      enabled: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}enabled'])!,
      installedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}installed_at'])!,
    );
  }

  @override
  $PluginRegistryTable createAlias(String alias) {
    return $PluginRegistryTable(attachedDatabase, alias);
  }
}

class PluginRegistryData extends DataClass
    implements Insertable<PluginRegistryData> {
  final String id;
  final String name;
  final String version;
  final String author;
  final String description;
  final String entryPath;
  final bool enabled;
  final DateTime installedAt;
  const PluginRegistryData(
      {required this.id,
      required this.name,
      required this.version,
      required this.author,
      required this.description,
      required this.entryPath,
      required this.enabled,
      required this.installedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['version'] = Variable<String>(version);
    map['author'] = Variable<String>(author);
    map['description'] = Variable<String>(description);
    map['entry_path'] = Variable<String>(entryPath);
    map['enabled'] = Variable<bool>(enabled);
    map['installed_at'] = Variable<DateTime>(installedAt);
    return map;
  }

  PluginRegistryCompanion toCompanion(bool nullToAbsent) {
    return PluginRegistryCompanion(
      id: Value(id),
      name: Value(name),
      version: Value(version),
      author: Value(author),
      description: Value(description),
      entryPath: Value(entryPath),
      enabled: Value(enabled),
      installedAt: Value(installedAt),
    );
  }

  factory PluginRegistryData.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PluginRegistryData(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      version: serializer.fromJson<String>(json['version']),
      author: serializer.fromJson<String>(json['author']),
      description: serializer.fromJson<String>(json['description']),
      entryPath: serializer.fromJson<String>(json['entryPath']),
      enabled: serializer.fromJson<bool>(json['enabled']),
      installedAt: serializer.fromJson<DateTime>(json['installedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'version': serializer.toJson<String>(version),
      'author': serializer.toJson<String>(author),
      'description': serializer.toJson<String>(description),
      'entryPath': serializer.toJson<String>(entryPath),
      'enabled': serializer.toJson<bool>(enabled),
      'installedAt': serializer.toJson<DateTime>(installedAt),
    };
  }

  PluginRegistryData copyWith(
          {String? id,
          String? name,
          String? version,
          String? author,
          String? description,
          String? entryPath,
          bool? enabled,
          DateTime? installedAt}) =>
      PluginRegistryData(
        id: id ?? this.id,
        name: name ?? this.name,
        version: version ?? this.version,
        author: author ?? this.author,
        description: description ?? this.description,
        entryPath: entryPath ?? this.entryPath,
        enabled: enabled ?? this.enabled,
        installedAt: installedAt ?? this.installedAt,
      );
  PluginRegistryData copyWithCompanion(PluginRegistryCompanion data) {
    return PluginRegistryData(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      version: data.version.present ? data.version.value : this.version,
      author: data.author.present ? data.author.value : this.author,
      description:
          data.description.present ? data.description.value : this.description,
      entryPath: data.entryPath.present ? data.entryPath.value : this.entryPath,
      enabled: data.enabled.present ? data.enabled.value : this.enabled,
      installedAt:
          data.installedAt.present ? data.installedAt.value : this.installedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PluginRegistryData(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('version: $version, ')
          ..write('author: $author, ')
          ..write('description: $description, ')
          ..write('entryPath: $entryPath, ')
          ..write('enabled: $enabled, ')
          ..write('installedAt: $installedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id, name, version, author, description, entryPath, enabled, installedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PluginRegistryData &&
          other.id == this.id &&
          other.name == this.name &&
          other.version == this.version &&
          other.author == this.author &&
          other.description == this.description &&
          other.entryPath == this.entryPath &&
          other.enabled == this.enabled &&
          other.installedAt == this.installedAt);
}

class PluginRegistryCompanion extends UpdateCompanion<PluginRegistryData> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> version;
  final Value<String> author;
  final Value<String> description;
  final Value<String> entryPath;
  final Value<bool> enabled;
  final Value<DateTime> installedAt;
  final Value<int> rowid;
  const PluginRegistryCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.version = const Value.absent(),
    this.author = const Value.absent(),
    this.description = const Value.absent(),
    this.entryPath = const Value.absent(),
    this.enabled = const Value.absent(),
    this.installedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PluginRegistryCompanion.insert({
    required String id,
    required String name,
    required String version,
    this.author = const Value.absent(),
    this.description = const Value.absent(),
    required String entryPath,
    this.enabled = const Value.absent(),
    required DateTime installedAt,
    this.rowid = const Value.absent(),
  })  : id = Value(id),
        name = Value(name),
        version = Value(version),
        entryPath = Value(entryPath),
        installedAt = Value(installedAt);
  static Insertable<PluginRegistryData> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? version,
    Expression<String>? author,
    Expression<String>? description,
    Expression<String>? entryPath,
    Expression<bool>? enabled,
    Expression<DateTime>? installedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (version != null) 'version': version,
      if (author != null) 'author': author,
      if (description != null) 'description': description,
      if (entryPath != null) 'entry_path': entryPath,
      if (enabled != null) 'enabled': enabled,
      if (installedAt != null) 'installed_at': installedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PluginRegistryCompanion copyWith(
      {Value<String>? id,
      Value<String>? name,
      Value<String>? version,
      Value<String>? author,
      Value<String>? description,
      Value<String>? entryPath,
      Value<bool>? enabled,
      Value<DateTime>? installedAt,
      Value<int>? rowid}) {
    return PluginRegistryCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      version: version ?? this.version,
      author: author ?? this.author,
      description: description ?? this.description,
      entryPath: entryPath ?? this.entryPath,
      enabled: enabled ?? this.enabled,
      installedAt: installedAt ?? this.installedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (version.present) {
      map['version'] = Variable<String>(version.value);
    }
    if (author.present) {
      map['author'] = Variable<String>(author.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (entryPath.present) {
      map['entry_path'] = Variable<String>(entryPath.value);
    }
    if (enabled.present) {
      map['enabled'] = Variable<bool>(enabled.value);
    }
    if (installedAt.present) {
      map['installed_at'] = Variable<DateTime>(installedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PluginRegistryCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('version: $version, ')
          ..write('author: $author, ')
          ..write('description: $description, ')
          ..write('entryPath: $entryPath, ')
          ..write('enabled: $enabled, ')
          ..write('installedAt: $installedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PluginPermissionsTable extends PluginPermissions
    with TableInfo<$PluginPermissionsTable, PluginPermission> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PluginPermissionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _pluginIdMeta =
      const VerificationMeta('pluginId');
  @override
  late final GeneratedColumn<String> pluginId = GeneratedColumn<String>(
      'plugin_id', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES plugin_registry (id) ON DELETE CASCADE'));
  static const VerificationMeta _permissionMeta =
      const VerificationMeta('permission');
  @override
  late final GeneratedColumn<String> permission = GeneratedColumn<String>(
      'permission', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _grantedMeta =
      const VerificationMeta('granted');
  @override
  late final GeneratedColumn<bool> granted = GeneratedColumn<bool>(
      'granted', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("granted" IN (0, 1))'),
      defaultValue: const Constant(false));
  @override
  List<GeneratedColumn> get $columns => [pluginId, permission, granted];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'plugin_permissions';
  @override
  VerificationContext validateIntegrity(Insertable<PluginPermission> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('plugin_id')) {
      context.handle(_pluginIdMeta,
          pluginId.isAcceptableOrUnknown(data['plugin_id']!, _pluginIdMeta));
    } else if (isInserting) {
      context.missing(_pluginIdMeta);
    }
    if (data.containsKey('permission')) {
      context.handle(
          _permissionMeta,
          permission.isAcceptableOrUnknown(
              data['permission']!, _permissionMeta));
    } else if (isInserting) {
      context.missing(_permissionMeta);
    }
    if (data.containsKey('granted')) {
      context.handle(_grantedMeta,
          granted.isAcceptableOrUnknown(data['granted']!, _grantedMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {pluginId, permission};
  @override
  PluginPermission map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PluginPermission(
      pluginId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}plugin_id'])!,
      permission: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}permission'])!,
      granted: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}granted'])!,
    );
  }

  @override
  $PluginPermissionsTable createAlias(String alias) {
    return $PluginPermissionsTable(attachedDatabase, alias);
  }
}

class PluginPermission extends DataClass
    implements Insertable<PluginPermission> {
  final String pluginId;
  final String permission;
  final bool granted;
  const PluginPermission(
      {required this.pluginId,
      required this.permission,
      required this.granted});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['plugin_id'] = Variable<String>(pluginId);
    map['permission'] = Variable<String>(permission);
    map['granted'] = Variable<bool>(granted);
    return map;
  }

  PluginPermissionsCompanion toCompanion(bool nullToAbsent) {
    return PluginPermissionsCompanion(
      pluginId: Value(pluginId),
      permission: Value(permission),
      granted: Value(granted),
    );
  }

  factory PluginPermission.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PluginPermission(
      pluginId: serializer.fromJson<String>(json['pluginId']),
      permission: serializer.fromJson<String>(json['permission']),
      granted: serializer.fromJson<bool>(json['granted']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'pluginId': serializer.toJson<String>(pluginId),
      'permission': serializer.toJson<String>(permission),
      'granted': serializer.toJson<bool>(granted),
    };
  }

  PluginPermission copyWith(
          {String? pluginId, String? permission, bool? granted}) =>
      PluginPermission(
        pluginId: pluginId ?? this.pluginId,
        permission: permission ?? this.permission,
        granted: granted ?? this.granted,
      );
  PluginPermission copyWithCompanion(PluginPermissionsCompanion data) {
    return PluginPermission(
      pluginId: data.pluginId.present ? data.pluginId.value : this.pluginId,
      permission:
          data.permission.present ? data.permission.value : this.permission,
      granted: data.granted.present ? data.granted.value : this.granted,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PluginPermission(')
          ..write('pluginId: $pluginId, ')
          ..write('permission: $permission, ')
          ..write('granted: $granted')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(pluginId, permission, granted);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PluginPermission &&
          other.pluginId == this.pluginId &&
          other.permission == this.permission &&
          other.granted == this.granted);
}

class PluginPermissionsCompanion extends UpdateCompanion<PluginPermission> {
  final Value<String> pluginId;
  final Value<String> permission;
  final Value<bool> granted;
  final Value<int> rowid;
  const PluginPermissionsCompanion({
    this.pluginId = const Value.absent(),
    this.permission = const Value.absent(),
    this.granted = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PluginPermissionsCompanion.insert({
    required String pluginId,
    required String permission,
    this.granted = const Value.absent(),
    this.rowid = const Value.absent(),
  })  : pluginId = Value(pluginId),
        permission = Value(permission);
  static Insertable<PluginPermission> custom({
    Expression<String>? pluginId,
    Expression<String>? permission,
    Expression<bool>? granted,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (pluginId != null) 'plugin_id': pluginId,
      if (permission != null) 'permission': permission,
      if (granted != null) 'granted': granted,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PluginPermissionsCompanion copyWith(
      {Value<String>? pluginId,
      Value<String>? permission,
      Value<bool>? granted,
      Value<int>? rowid}) {
    return PluginPermissionsCompanion(
      pluginId: pluginId ?? this.pluginId,
      permission: permission ?? this.permission,
      granted: granted ?? this.granted,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (pluginId.present) {
      map['plugin_id'] = Variable<String>(pluginId.value);
    }
    if (permission.present) {
      map['permission'] = Variable<String>(permission.value);
    }
    if (granted.present) {
      map['granted'] = Variable<bool>(granted.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PluginPermissionsCompanion(')
          ..write('pluginId: $pluginId, ')
          ..write('permission: $permission, ')
          ..write('granted: $granted, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PluginStorageTable extends PluginStorage
    with TableInfo<$PluginStorageTable, PluginStorageData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PluginStorageTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _pluginIdMeta =
      const VerificationMeta('pluginId');
  @override
  late final GeneratedColumn<String> pluginId = GeneratedColumn<String>(
      'plugin_id', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES plugin_registry (id) ON DELETE CASCADE'));
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
      'key', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
      'value', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  @override
  List<GeneratedColumn> get $columns => [pluginId, key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'plugin_storage';
  @override
  VerificationContext validateIntegrity(Insertable<PluginStorageData> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('plugin_id')) {
      context.handle(_pluginIdMeta,
          pluginId.isAcceptableOrUnknown(data['plugin_id']!, _pluginIdMeta));
    } else if (isInserting) {
      context.missing(_pluginIdMeta);
    }
    if (data.containsKey('key')) {
      context.handle(
          _keyMeta, key.isAcceptableOrUnknown(data['key']!, _keyMeta));
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
          _valueMeta, value.isAcceptableOrUnknown(data['value']!, _valueMeta));
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {pluginId, key};
  @override
  PluginStorageData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PluginStorageData(
      pluginId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}plugin_id'])!,
      key: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}key'])!,
      value: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}value'])!,
    );
  }

  @override
  $PluginStorageTable createAlias(String alias) {
    return $PluginStorageTable(attachedDatabase, alias);
  }
}

class PluginStorageData extends DataClass
    implements Insertable<PluginStorageData> {
  final String pluginId;
  final String key;
  final String value;
  const PluginStorageData(
      {required this.pluginId, required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['plugin_id'] = Variable<String>(pluginId);
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  PluginStorageCompanion toCompanion(bool nullToAbsent) {
    return PluginStorageCompanion(
      pluginId: Value(pluginId),
      key: Value(key),
      value: Value(value),
    );
  }

  factory PluginStorageData.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PluginStorageData(
      pluginId: serializer.fromJson<String>(json['pluginId']),
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'pluginId': serializer.toJson<String>(pluginId),
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  PluginStorageData copyWith({String? pluginId, String? key, String? value}) =>
      PluginStorageData(
        pluginId: pluginId ?? this.pluginId,
        key: key ?? this.key,
        value: value ?? this.value,
      );
  PluginStorageData copyWithCompanion(PluginStorageCompanion data) {
    return PluginStorageData(
      pluginId: data.pluginId.present ? data.pluginId.value : this.pluginId,
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PluginStorageData(')
          ..write('pluginId: $pluginId, ')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(pluginId, key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PluginStorageData &&
          other.pluginId == this.pluginId &&
          other.key == this.key &&
          other.value == this.value);
}

class PluginStorageCompanion extends UpdateCompanion<PluginStorageData> {
  final Value<String> pluginId;
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const PluginStorageCompanion({
    this.pluginId = const Value.absent(),
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PluginStorageCompanion.insert({
    required String pluginId,
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  })  : pluginId = Value(pluginId),
        key = Value(key),
        value = Value(value);
  static Insertable<PluginStorageData> custom({
    Expression<String>? pluginId,
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (pluginId != null) 'plugin_id': pluginId,
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PluginStorageCompanion copyWith(
      {Value<String>? pluginId,
      Value<String>? key,
      Value<String>? value,
      Value<int>? rowid}) {
    return PluginStorageCompanion(
      pluginId: pluginId ?? this.pluginId,
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (pluginId.present) {
      map['plugin_id'] = Variable<String>(pluginId.value);
    }
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PluginStorageCompanion(')
          ..write('pluginId: $pluginId, ')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TimeCapsulesTable extends TimeCapsules
    with TableInfo<$TimeCapsulesTable, TimeCapsule> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TimeCapsulesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
      'title', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _contentMeta =
      const VerificationMeta('content');
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
      'content', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _openDateMeta =
      const VerificationMeta('openDate');
  @override
  late final GeneratedColumn<DateTime> openDate = GeneratedColumn<DateTime>(
      'open_date', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _isOpenedMeta =
      const VerificationMeta('isOpened');
  @override
  late final GeneratedColumn<bool> isOpened = GeneratedColumn<bool>(
      'is_opened', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("is_opened" IN (0, 1))'),
      defaultValue: const Constant(false));
  @override
  List<GeneratedColumn> get $columns =>
      [id, title, content, openDate, createdAt, isOpened];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'time_capsules';
  @override
  VerificationContext validateIntegrity(Insertable<TimeCapsule> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('title')) {
      context.handle(
          _titleMeta, title.isAcceptableOrUnknown(data['title']!, _titleMeta));
    }
    if (data.containsKey('content')) {
      context.handle(_contentMeta,
          content.isAcceptableOrUnknown(data['content']!, _contentMeta));
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    if (data.containsKey('open_date')) {
      context.handle(_openDateMeta,
          openDate.isAcceptableOrUnknown(data['open_date']!, _openDateMeta));
    } else if (isInserting) {
      context.missing(_openDateMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('is_opened')) {
      context.handle(_isOpenedMeta,
          isOpened.isAcceptableOrUnknown(data['is_opened']!, _isOpenedMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TimeCapsule map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TimeCapsule(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      title: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}title'])!,
      content: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}content'])!,
      openDate: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}open_date'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      isOpened: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}is_opened'])!,
    );
  }

  @override
  $TimeCapsulesTable createAlias(String alias) {
    return $TimeCapsulesTable(attachedDatabase, alias);
  }
}

class TimeCapsule extends DataClass implements Insertable<TimeCapsule> {
  final int id;
  final String title;
  final String content;
  final DateTime openDate;
  final DateTime createdAt;
  final bool isOpened;
  const TimeCapsule(
      {required this.id,
      required this.title,
      required this.content,
      required this.openDate,
      required this.createdAt,
      required this.isOpened});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['title'] = Variable<String>(title);
    map['content'] = Variable<String>(content);
    map['open_date'] = Variable<DateTime>(openDate);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['is_opened'] = Variable<bool>(isOpened);
    return map;
  }

  TimeCapsulesCompanion toCompanion(bool nullToAbsent) {
    return TimeCapsulesCompanion(
      id: Value(id),
      title: Value(title),
      content: Value(content),
      openDate: Value(openDate),
      createdAt: Value(createdAt),
      isOpened: Value(isOpened),
    );
  }

  factory TimeCapsule.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TimeCapsule(
      id: serializer.fromJson<int>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      content: serializer.fromJson<String>(json['content']),
      openDate: serializer.fromJson<DateTime>(json['openDate']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      isOpened: serializer.fromJson<bool>(json['isOpened']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'title': serializer.toJson<String>(title),
      'content': serializer.toJson<String>(content),
      'openDate': serializer.toJson<DateTime>(openDate),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'isOpened': serializer.toJson<bool>(isOpened),
    };
  }

  TimeCapsule copyWith(
          {int? id,
          String? title,
          String? content,
          DateTime? openDate,
          DateTime? createdAt,
          bool? isOpened}) =>
      TimeCapsule(
        id: id ?? this.id,
        title: title ?? this.title,
        content: content ?? this.content,
        openDate: openDate ?? this.openDate,
        createdAt: createdAt ?? this.createdAt,
        isOpened: isOpened ?? this.isOpened,
      );
  TimeCapsule copyWithCompanion(TimeCapsulesCompanion data) {
    return TimeCapsule(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      content: data.content.present ? data.content.value : this.content,
      openDate: data.openDate.present ? data.openDate.value : this.openDate,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      isOpened: data.isOpened.present ? data.isOpened.value : this.isOpened,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TimeCapsule(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('content: $content, ')
          ..write('openDate: $openDate, ')
          ..write('createdAt: $createdAt, ')
          ..write('isOpened: $isOpened')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, title, content, openDate, createdAt, isOpened);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TimeCapsule &&
          other.id == this.id &&
          other.title == this.title &&
          other.content == this.content &&
          other.openDate == this.openDate &&
          other.createdAt == this.createdAt &&
          other.isOpened == this.isOpened);
}

class TimeCapsulesCompanion extends UpdateCompanion<TimeCapsule> {
  final Value<int> id;
  final Value<String> title;
  final Value<String> content;
  final Value<DateTime> openDate;
  final Value<DateTime> createdAt;
  final Value<bool> isOpened;
  const TimeCapsulesCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.content = const Value.absent(),
    this.openDate = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.isOpened = const Value.absent(),
  });
  TimeCapsulesCompanion.insert({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    required String content,
    required DateTime openDate,
    required DateTime createdAt,
    this.isOpened = const Value.absent(),
  })  : content = Value(content),
        openDate = Value(openDate),
        createdAt = Value(createdAt);
  static Insertable<TimeCapsule> custom({
    Expression<int>? id,
    Expression<String>? title,
    Expression<String>? content,
    Expression<DateTime>? openDate,
    Expression<DateTime>? createdAt,
    Expression<bool>? isOpened,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (content != null) 'content': content,
      if (openDate != null) 'open_date': openDate,
      if (createdAt != null) 'created_at': createdAt,
      if (isOpened != null) 'is_opened': isOpened,
    });
  }

  TimeCapsulesCompanion copyWith(
      {Value<int>? id,
      Value<String>? title,
      Value<String>? content,
      Value<DateTime>? openDate,
      Value<DateTime>? createdAt,
      Value<bool>? isOpened}) {
    return TimeCapsulesCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      openDate: openDate ?? this.openDate,
      createdAt: createdAt ?? this.createdAt,
      isOpened: isOpened ?? this.isOpened,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (openDate.present) {
      map['open_date'] = Variable<DateTime>(openDate.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (isOpened.present) {
      map['is_opened'] = Variable<bool>(isOpened.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TimeCapsulesCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('content: $content, ')
          ..write('openDate: $openDate, ')
          ..write('createdAt: $createdAt, ')
          ..write('isOpened: $isOpened')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $DiaryEntriesTable diaryEntries = $DiaryEntriesTable(this);
  late final $DailyMoodsTable dailyMoods = $DailyMoodsTable(this);
  late final $MoodTypesTable moodTypes = $MoodTypesTable(this);
  late final $DiaryTagsTable diaryTags = $DiaryTagsTable(this);
  late final $DiaryEntryTagsTable diaryEntryTags = $DiaryEntryTagsTable(this);
  late final $DiaryImagesTable diaryImages = $DiaryImagesTable(this);
  late final $AppSettingsTable appSettings = $AppSettingsTable(this);
  late final $PluginRegistryTable pluginRegistry = $PluginRegistryTable(this);
  late final $PluginPermissionsTable pluginPermissions =
      $PluginPermissionsTable(this);
  late final $PluginStorageTable pluginStorage = $PluginStorageTable(this);
  late final $TimeCapsulesTable timeCapsules = $TimeCapsulesTable(this);
  late final DiaryDao diaryDao = DiaryDao(this as AppDatabase);
  late final MoodDao moodDao = MoodDao(this as AppDatabase);
  late final TagDao tagDao = TagDao(this as AppDatabase);
  late final SettingsDao settingsDao = SettingsDao(this as AppDatabase);
  late final PluginDao pluginDao = PluginDao(this as AppDatabase);
  late final CapsuleDao capsuleDao = CapsuleDao(this as AppDatabase);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
        diaryEntries,
        dailyMoods,
        moodTypes,
        diaryTags,
        diaryEntryTags,
        diaryImages,
        appSettings,
        pluginRegistry,
        pluginPermissions,
        pluginStorage,
        timeCapsules
      ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules(
        [
          WritePropagation(
            on: TableUpdateQuery.onTableName('diary_entries',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('diary_entry_tags', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('diary_tags',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('diary_entry_tags', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('diary_entries',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('diary_images', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('plugin_registry',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('plugin_permissions', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('plugin_registry',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('plugin_storage', kind: UpdateKind.delete),
            ],
          ),
        ],
      );
}

typedef $$DiaryEntriesTableCreateCompanionBuilder = DiaryEntriesCompanion
    Function({
  Value<int> id,
  Value<String> title,
  Value<String> content,
  required DateTime entryDate,
  required DateTime createdAt,
  required DateTime updatedAt,
});
typedef $$DiaryEntriesTableUpdateCompanionBuilder = DiaryEntriesCompanion
    Function({
  Value<int> id,
  Value<String> title,
  Value<String> content,
  Value<DateTime> entryDate,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
});

final class $$DiaryEntriesTableReferences
    extends BaseReferences<_$AppDatabase, $DiaryEntriesTable, DiaryEntry> {
  $$DiaryEntriesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$DiaryEntryTagsTable, List<DiaryEntryTag>>
      _diaryEntryTagsRefsTable(_$AppDatabase db) =>
          MultiTypedResultKey.fromTable(db.diaryEntryTags,
              aliasName: $_aliasNameGenerator(
                  db.diaryEntries.id, db.diaryEntryTags.entryId));

  $$DiaryEntryTagsTableProcessedTableManager get diaryEntryTagsRefs {
    final manager = $$DiaryEntryTagsTableTableManager($_db, $_db.diaryEntryTags)
        .filter((f) => f.entryId.id($_item.id));

    final cache = $_typedResult.readTableOrNull(_diaryEntryTagsRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$DiaryImagesTable, List<DiaryImage>>
      _diaryImagesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
          db.diaryImages,
          aliasName:
              $_aliasNameGenerator(db.diaryEntries.id, db.diaryImages.entryId));

  $$DiaryImagesTableProcessedTableManager get diaryImagesRefs {
    final manager = $$DiaryImagesTableTableManager($_db, $_db.diaryImages)
        .filter((f) => f.entryId.id($_item.id));

    final cache = $_typedResult.readTableOrNull(_diaryImagesRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$DiaryEntriesTableFilterComposer
    extends Composer<_$AppDatabase, $DiaryEntriesTable> {
  $$DiaryEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get content => $composableBuilder(
      column: $table.content, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get entryDate => $composableBuilder(
      column: $table.entryDate, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  Expression<bool> diaryEntryTagsRefs(
      Expression<bool> Function($$DiaryEntryTagsTableFilterComposer f) f) {
    final $$DiaryEntryTagsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.diaryEntryTags,
        getReferencedColumn: (t) => t.entryId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DiaryEntryTagsTableFilterComposer(
              $db: $db,
              $table: $db.diaryEntryTags,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<bool> diaryImagesRefs(
      Expression<bool> Function($$DiaryImagesTableFilterComposer f) f) {
    final $$DiaryImagesTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.diaryImages,
        getReferencedColumn: (t) => t.entryId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DiaryImagesTableFilterComposer(
              $db: $db,
              $table: $db.diaryImages,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$DiaryEntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $DiaryEntriesTable> {
  $$DiaryEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get content => $composableBuilder(
      column: $table.content, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get entryDate => $composableBuilder(
      column: $table.entryDate, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));
}

class $$DiaryEntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $DiaryEntriesTable> {
  $$DiaryEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<DateTime> get entryDate =>
      $composableBuilder(column: $table.entryDate, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  Expression<T> diaryEntryTagsRefs<T extends Object>(
      Expression<T> Function($$DiaryEntryTagsTableAnnotationComposer a) f) {
    final $$DiaryEntryTagsTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.diaryEntryTags,
        getReferencedColumn: (t) => t.entryId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DiaryEntryTagsTableAnnotationComposer(
              $db: $db,
              $table: $db.diaryEntryTags,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<T> diaryImagesRefs<T extends Object>(
      Expression<T> Function($$DiaryImagesTableAnnotationComposer a) f) {
    final $$DiaryImagesTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.diaryImages,
        getReferencedColumn: (t) => t.entryId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DiaryImagesTableAnnotationComposer(
              $db: $db,
              $table: $db.diaryImages,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$DiaryEntriesTableTableManager extends RootTableManager<
    _$AppDatabase,
    $DiaryEntriesTable,
    DiaryEntry,
    $$DiaryEntriesTableFilterComposer,
    $$DiaryEntriesTableOrderingComposer,
    $$DiaryEntriesTableAnnotationComposer,
    $$DiaryEntriesTableCreateCompanionBuilder,
    $$DiaryEntriesTableUpdateCompanionBuilder,
    (DiaryEntry, $$DiaryEntriesTableReferences),
    DiaryEntry,
    PrefetchHooks Function({bool diaryEntryTagsRefs, bool diaryImagesRefs})> {
  $$DiaryEntriesTableTableManager(_$AppDatabase db, $DiaryEntriesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DiaryEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DiaryEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DiaryEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> title = const Value.absent(),
            Value<String> content = const Value.absent(),
            Value<DateTime> entryDate = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              DiaryEntriesCompanion(
            id: id,
            title: title,
            content: content,
            entryDate: entryDate,
            createdAt: createdAt,
            updatedAt: updatedAt,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> title = const Value.absent(),
            Value<String> content = const Value.absent(),
            required DateTime entryDate,
            required DateTime createdAt,
            required DateTime updatedAt,
          }) =>
              DiaryEntriesCompanion.insert(
            id: id,
            title: title,
            content: content,
            entryDate: entryDate,
            createdAt: createdAt,
            updatedAt: updatedAt,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$DiaryEntriesTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: (
              {diaryEntryTagsRefs = false, diaryImagesRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (diaryEntryTagsRefs) db.diaryEntryTags,
                if (diaryImagesRefs) db.diaryImages
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (diaryEntryTagsRefs)
                    await $_getPrefetchedData(
                        currentTable: table,
                        referencedTable: $$DiaryEntriesTableReferences
                            ._diaryEntryTagsRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$DiaryEntriesTableReferences(db, table, p0)
                                .diaryEntryTagsRefs,
                        referencedItemsForCurrentItem: (item,
                                referencedItems) =>
                            referencedItems.where((e) => e.entryId == item.id),
                        typedResults: items),
                  if (diaryImagesRefs)
                    await $_getPrefetchedData(
                        currentTable: table,
                        referencedTable: $$DiaryEntriesTableReferences
                            ._diaryImagesRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$DiaryEntriesTableReferences(db, table, p0)
                                .diaryImagesRefs,
                        referencedItemsForCurrentItem: (item,
                                referencedItems) =>
                            referencedItems.where((e) => e.entryId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
        ));
}

typedef $$DiaryEntriesTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $DiaryEntriesTable,
    DiaryEntry,
    $$DiaryEntriesTableFilterComposer,
    $$DiaryEntriesTableOrderingComposer,
    $$DiaryEntriesTableAnnotationComposer,
    $$DiaryEntriesTableCreateCompanionBuilder,
    $$DiaryEntriesTableUpdateCompanionBuilder,
    (DiaryEntry, $$DiaryEntriesTableReferences),
    DiaryEntry,
    PrefetchHooks Function({bool diaryEntryTagsRefs, bool diaryImagesRefs})>;
typedef $$DailyMoodsTableCreateCompanionBuilder = DailyMoodsCompanion Function({
  Value<int> id,
  required DateTime date,
  required String moodTypeId,
  Value<String?> note,
  required DateTime updatedAt,
});
typedef $$DailyMoodsTableUpdateCompanionBuilder = DailyMoodsCompanion Function({
  Value<int> id,
  Value<DateTime> date,
  Value<String> moodTypeId,
  Value<String?> note,
  Value<DateTime> updatedAt,
});

class $$DailyMoodsTableFilterComposer
    extends Composer<_$AppDatabase, $DailyMoodsTable> {
  $$DailyMoodsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get date => $composableBuilder(
      column: $table.date, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get moodTypeId => $composableBuilder(
      column: $table.moodTypeId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get note => $composableBuilder(
      column: $table.note, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));
}

class $$DailyMoodsTableOrderingComposer
    extends Composer<_$AppDatabase, $DailyMoodsTable> {
  $$DailyMoodsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get date => $composableBuilder(
      column: $table.date, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get moodTypeId => $composableBuilder(
      column: $table.moodTypeId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get note => $composableBuilder(
      column: $table.note, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));
}

class $$DailyMoodsTableAnnotationComposer
    extends Composer<_$AppDatabase, $DailyMoodsTable> {
  $$DailyMoodsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<DateTime> get date =>
      $composableBuilder(column: $table.date, builder: (column) => column);

  GeneratedColumn<String> get moodTypeId => $composableBuilder(
      column: $table.moodTypeId, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$DailyMoodsTableTableManager extends RootTableManager<
    _$AppDatabase,
    $DailyMoodsTable,
    DailyMood,
    $$DailyMoodsTableFilterComposer,
    $$DailyMoodsTableOrderingComposer,
    $$DailyMoodsTableAnnotationComposer,
    $$DailyMoodsTableCreateCompanionBuilder,
    $$DailyMoodsTableUpdateCompanionBuilder,
    (DailyMood, BaseReferences<_$AppDatabase, $DailyMoodsTable, DailyMood>),
    DailyMood,
    PrefetchHooks Function()> {
  $$DailyMoodsTableTableManager(_$AppDatabase db, $DailyMoodsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DailyMoodsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DailyMoodsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DailyMoodsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<DateTime> date = const Value.absent(),
            Value<String> moodTypeId = const Value.absent(),
            Value<String?> note = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              DailyMoodsCompanion(
            id: id,
            date: date,
            moodTypeId: moodTypeId,
            note: note,
            updatedAt: updatedAt,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required DateTime date,
            required String moodTypeId,
            Value<String?> note = const Value.absent(),
            required DateTime updatedAt,
          }) =>
              DailyMoodsCompanion.insert(
            id: id,
            date: date,
            moodTypeId: moodTypeId,
            note: note,
            updatedAt: updatedAt,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$DailyMoodsTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $DailyMoodsTable,
    DailyMood,
    $$DailyMoodsTableFilterComposer,
    $$DailyMoodsTableOrderingComposer,
    $$DailyMoodsTableAnnotationComposer,
    $$DailyMoodsTableCreateCompanionBuilder,
    $$DailyMoodsTableUpdateCompanionBuilder,
    (DailyMood, BaseReferences<_$AppDatabase, $DailyMoodsTable, DailyMood>),
    DailyMood,
    PrefetchHooks Function()>;
typedef $$MoodTypesTableCreateCompanionBuilder = MoodTypesCompanion Function({
  required String id,
  required String name,
  required int colorValue,
  required String iconName,
  Value<bool> isCustom,
  Value<int> rowid,
});
typedef $$MoodTypesTableUpdateCompanionBuilder = MoodTypesCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<int> colorValue,
  Value<String> iconName,
  Value<bool> isCustom,
  Value<int> rowid,
});

class $$MoodTypesTableFilterComposer
    extends Composer<_$AppDatabase, $MoodTypesTable> {
  $$MoodTypesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get colorValue => $composableBuilder(
      column: $table.colorValue, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get iconName => $composableBuilder(
      column: $table.iconName, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get isCustom => $composableBuilder(
      column: $table.isCustom, builder: (column) => ColumnFilters(column));
}

class $$MoodTypesTableOrderingComposer
    extends Composer<_$AppDatabase, $MoodTypesTable> {
  $$MoodTypesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get colorValue => $composableBuilder(
      column: $table.colorValue, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get iconName => $composableBuilder(
      column: $table.iconName, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get isCustom => $composableBuilder(
      column: $table.isCustom, builder: (column) => ColumnOrderings(column));
}

class $$MoodTypesTableAnnotationComposer
    extends Composer<_$AppDatabase, $MoodTypesTable> {
  $$MoodTypesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get colorValue => $composableBuilder(
      column: $table.colorValue, builder: (column) => column);

  GeneratedColumn<String> get iconName =>
      $composableBuilder(column: $table.iconName, builder: (column) => column);

  GeneratedColumn<bool> get isCustom =>
      $composableBuilder(column: $table.isCustom, builder: (column) => column);
}

class $$MoodTypesTableTableManager extends RootTableManager<
    _$AppDatabase,
    $MoodTypesTable,
    MoodType,
    $$MoodTypesTableFilterComposer,
    $$MoodTypesTableOrderingComposer,
    $$MoodTypesTableAnnotationComposer,
    $$MoodTypesTableCreateCompanionBuilder,
    $$MoodTypesTableUpdateCompanionBuilder,
    (MoodType, BaseReferences<_$AppDatabase, $MoodTypesTable, MoodType>),
    MoodType,
    PrefetchHooks Function()> {
  $$MoodTypesTableTableManager(_$AppDatabase db, $MoodTypesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MoodTypesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MoodTypesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MoodTypesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> name = const Value.absent(),
            Value<int> colorValue = const Value.absent(),
            Value<String> iconName = const Value.absent(),
            Value<bool> isCustom = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              MoodTypesCompanion(
            id: id,
            name: name,
            colorValue: colorValue,
            iconName: iconName,
            isCustom: isCustom,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String id,
            required String name,
            required int colorValue,
            required String iconName,
            Value<bool> isCustom = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              MoodTypesCompanion.insert(
            id: id,
            name: name,
            colorValue: colorValue,
            iconName: iconName,
            isCustom: isCustom,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$MoodTypesTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $MoodTypesTable,
    MoodType,
    $$MoodTypesTableFilterComposer,
    $$MoodTypesTableOrderingComposer,
    $$MoodTypesTableAnnotationComposer,
    $$MoodTypesTableCreateCompanionBuilder,
    $$MoodTypesTableUpdateCompanionBuilder,
    (MoodType, BaseReferences<_$AppDatabase, $MoodTypesTable, MoodType>),
    MoodType,
    PrefetchHooks Function()>;
typedef $$DiaryTagsTableCreateCompanionBuilder = DiaryTagsCompanion Function({
  Value<int> id,
  required String name,
  required DateTime createdAt,
});
typedef $$DiaryTagsTableUpdateCompanionBuilder = DiaryTagsCompanion Function({
  Value<int> id,
  Value<String> name,
  Value<DateTime> createdAt,
});

final class $$DiaryTagsTableReferences
    extends BaseReferences<_$AppDatabase, $DiaryTagsTable, DiaryTag> {
  $$DiaryTagsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$DiaryEntryTagsTable, List<DiaryEntryTag>>
      _diaryEntryTagsRefsTable(_$AppDatabase db) =>
          MultiTypedResultKey.fromTable(db.diaryEntryTags,
              aliasName: $_aliasNameGenerator(
                  db.diaryTags.id, db.diaryEntryTags.tagId));

  $$DiaryEntryTagsTableProcessedTableManager get diaryEntryTagsRefs {
    final manager = $$DiaryEntryTagsTableTableManager($_db, $_db.diaryEntryTags)
        .filter((f) => f.tagId.id($_item.id));

    final cache = $_typedResult.readTableOrNull(_diaryEntryTagsRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$DiaryTagsTableFilterComposer
    extends Composer<_$AppDatabase, $DiaryTagsTable> {
  $$DiaryTagsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  Expression<bool> diaryEntryTagsRefs(
      Expression<bool> Function($$DiaryEntryTagsTableFilterComposer f) f) {
    final $$DiaryEntryTagsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.diaryEntryTags,
        getReferencedColumn: (t) => t.tagId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DiaryEntryTagsTableFilterComposer(
              $db: $db,
              $table: $db.diaryEntryTags,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$DiaryTagsTableOrderingComposer
    extends Composer<_$AppDatabase, $DiaryTagsTable> {
  $$DiaryTagsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));
}

class $$DiaryTagsTableAnnotationComposer
    extends Composer<_$AppDatabase, $DiaryTagsTable> {
  $$DiaryTagsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  Expression<T> diaryEntryTagsRefs<T extends Object>(
      Expression<T> Function($$DiaryEntryTagsTableAnnotationComposer a) f) {
    final $$DiaryEntryTagsTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.diaryEntryTags,
        getReferencedColumn: (t) => t.tagId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DiaryEntryTagsTableAnnotationComposer(
              $db: $db,
              $table: $db.diaryEntryTags,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$DiaryTagsTableTableManager extends RootTableManager<
    _$AppDatabase,
    $DiaryTagsTable,
    DiaryTag,
    $$DiaryTagsTableFilterComposer,
    $$DiaryTagsTableOrderingComposer,
    $$DiaryTagsTableAnnotationComposer,
    $$DiaryTagsTableCreateCompanionBuilder,
    $$DiaryTagsTableUpdateCompanionBuilder,
    (DiaryTag, $$DiaryTagsTableReferences),
    DiaryTag,
    PrefetchHooks Function({bool diaryEntryTagsRefs})> {
  $$DiaryTagsTableTableManager(_$AppDatabase db, $DiaryTagsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DiaryTagsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DiaryTagsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DiaryTagsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> name = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
          }) =>
              DiaryTagsCompanion(
            id: id,
            name: name,
            createdAt: createdAt,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String name,
            required DateTime createdAt,
          }) =>
              DiaryTagsCompanion.insert(
            id: id,
            name: name,
            createdAt: createdAt,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$DiaryTagsTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({diaryEntryTagsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (diaryEntryTagsRefs) db.diaryEntryTags
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (diaryEntryTagsRefs)
                    await $_getPrefetchedData(
                        currentTable: table,
                        referencedTable: $$DiaryTagsTableReferences
                            ._diaryEntryTagsRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$DiaryTagsTableReferences(db, table, p0)
                                .diaryEntryTagsRefs,
                        referencedItemsForCurrentItem: (item,
                                referencedItems) =>
                            referencedItems.where((e) => e.tagId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
        ));
}

typedef $$DiaryTagsTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $DiaryTagsTable,
    DiaryTag,
    $$DiaryTagsTableFilterComposer,
    $$DiaryTagsTableOrderingComposer,
    $$DiaryTagsTableAnnotationComposer,
    $$DiaryTagsTableCreateCompanionBuilder,
    $$DiaryTagsTableUpdateCompanionBuilder,
    (DiaryTag, $$DiaryTagsTableReferences),
    DiaryTag,
    PrefetchHooks Function({bool diaryEntryTagsRefs})>;
typedef $$DiaryEntryTagsTableCreateCompanionBuilder = DiaryEntryTagsCompanion
    Function({
  required int entryId,
  required int tagId,
  Value<int> rowid,
});
typedef $$DiaryEntryTagsTableUpdateCompanionBuilder = DiaryEntryTagsCompanion
    Function({
  Value<int> entryId,
  Value<int> tagId,
  Value<int> rowid,
});

final class $$DiaryEntryTagsTableReferences
    extends BaseReferences<_$AppDatabase, $DiaryEntryTagsTable, DiaryEntryTag> {
  $$DiaryEntryTagsTableReferences(
      super.$_db, super.$_table, super.$_typedResult);

  static $DiaryEntriesTable _entryIdTable(_$AppDatabase db) =>
      db.diaryEntries.createAlias(
          $_aliasNameGenerator(db.diaryEntryTags.entryId, db.diaryEntries.id));

  $$DiaryEntriesTableProcessedTableManager get entryId {
    final manager = $$DiaryEntriesTableTableManager($_db, $_db.diaryEntries)
        .filter((f) => f.id($_item.entryId));
    final item = $_typedResult.readTableOrNull(_entryIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }

  static $DiaryTagsTable _tagIdTable(_$AppDatabase db) =>
      db.diaryTags.createAlias(
          $_aliasNameGenerator(db.diaryEntryTags.tagId, db.diaryTags.id));

  $$DiaryTagsTableProcessedTableManager get tagId {
    final manager = $$DiaryTagsTableTableManager($_db, $_db.diaryTags)
        .filter((f) => f.id($_item.tagId));
    final item = $_typedResult.readTableOrNull(_tagIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$DiaryEntryTagsTableFilterComposer
    extends Composer<_$AppDatabase, $DiaryEntryTagsTable> {
  $$DiaryEntryTagsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$DiaryEntriesTableFilterComposer get entryId {
    final $$DiaryEntriesTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.entryId,
        referencedTable: $db.diaryEntries,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DiaryEntriesTableFilterComposer(
              $db: $db,
              $table: $db.diaryEntries,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$DiaryTagsTableFilterComposer get tagId {
    final $$DiaryTagsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.tagId,
        referencedTable: $db.diaryTags,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DiaryTagsTableFilterComposer(
              $db: $db,
              $table: $db.diaryTags,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$DiaryEntryTagsTableOrderingComposer
    extends Composer<_$AppDatabase, $DiaryEntryTagsTable> {
  $$DiaryEntryTagsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$DiaryEntriesTableOrderingComposer get entryId {
    final $$DiaryEntriesTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.entryId,
        referencedTable: $db.diaryEntries,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DiaryEntriesTableOrderingComposer(
              $db: $db,
              $table: $db.diaryEntries,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$DiaryTagsTableOrderingComposer get tagId {
    final $$DiaryTagsTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.tagId,
        referencedTable: $db.diaryTags,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DiaryTagsTableOrderingComposer(
              $db: $db,
              $table: $db.diaryTags,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$DiaryEntryTagsTableAnnotationComposer
    extends Composer<_$AppDatabase, $DiaryEntryTagsTable> {
  $$DiaryEntryTagsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$DiaryEntriesTableAnnotationComposer get entryId {
    final $$DiaryEntriesTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.entryId,
        referencedTable: $db.diaryEntries,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DiaryEntriesTableAnnotationComposer(
              $db: $db,
              $table: $db.diaryEntries,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$DiaryTagsTableAnnotationComposer get tagId {
    final $$DiaryTagsTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.tagId,
        referencedTable: $db.diaryTags,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DiaryTagsTableAnnotationComposer(
              $db: $db,
              $table: $db.diaryTags,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$DiaryEntryTagsTableTableManager extends RootTableManager<
    _$AppDatabase,
    $DiaryEntryTagsTable,
    DiaryEntryTag,
    $$DiaryEntryTagsTableFilterComposer,
    $$DiaryEntryTagsTableOrderingComposer,
    $$DiaryEntryTagsTableAnnotationComposer,
    $$DiaryEntryTagsTableCreateCompanionBuilder,
    $$DiaryEntryTagsTableUpdateCompanionBuilder,
    (DiaryEntryTag, $$DiaryEntryTagsTableReferences),
    DiaryEntryTag,
    PrefetchHooks Function({bool entryId, bool tagId})> {
  $$DiaryEntryTagsTableTableManager(
      _$AppDatabase db, $DiaryEntryTagsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DiaryEntryTagsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DiaryEntryTagsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DiaryEntryTagsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> entryId = const Value.absent(),
            Value<int> tagId = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              DiaryEntryTagsCompanion(
            entryId: entryId,
            tagId: tagId,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required int entryId,
            required int tagId,
            Value<int> rowid = const Value.absent(),
          }) =>
              DiaryEntryTagsCompanion.insert(
            entryId: entryId,
            tagId: tagId,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$DiaryEntryTagsTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({entryId = false, tagId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (entryId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.entryId,
                    referencedTable:
                        $$DiaryEntryTagsTableReferences._entryIdTable(db),
                    referencedColumn:
                        $$DiaryEntryTagsTableReferences._entryIdTable(db).id,
                  ) as T;
                }
                if (tagId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.tagId,
                    referencedTable:
                        $$DiaryEntryTagsTableReferences._tagIdTable(db),
                    referencedColumn:
                        $$DiaryEntryTagsTableReferences._tagIdTable(db).id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ));
}

typedef $$DiaryEntryTagsTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $DiaryEntryTagsTable,
    DiaryEntryTag,
    $$DiaryEntryTagsTableFilterComposer,
    $$DiaryEntryTagsTableOrderingComposer,
    $$DiaryEntryTagsTableAnnotationComposer,
    $$DiaryEntryTagsTableCreateCompanionBuilder,
    $$DiaryEntryTagsTableUpdateCompanionBuilder,
    (DiaryEntryTag, $$DiaryEntryTagsTableReferences),
    DiaryEntryTag,
    PrefetchHooks Function({bool entryId, bool tagId})>;
typedef $$DiaryImagesTableCreateCompanionBuilder = DiaryImagesCompanion
    Function({
  Value<int> id,
  required int entryId,
  required String path,
  required DateTime createdAt,
});
typedef $$DiaryImagesTableUpdateCompanionBuilder = DiaryImagesCompanion
    Function({
  Value<int> id,
  Value<int> entryId,
  Value<String> path,
  Value<DateTime> createdAt,
});

final class $$DiaryImagesTableReferences
    extends BaseReferences<_$AppDatabase, $DiaryImagesTable, DiaryImage> {
  $$DiaryImagesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $DiaryEntriesTable _entryIdTable(_$AppDatabase db) =>
      db.diaryEntries.createAlias(
          $_aliasNameGenerator(db.diaryImages.entryId, db.diaryEntries.id));

  $$DiaryEntriesTableProcessedTableManager get entryId {
    final manager = $$DiaryEntriesTableTableManager($_db, $_db.diaryEntries)
        .filter((f) => f.id($_item.entryId));
    final item = $_typedResult.readTableOrNull(_entryIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$DiaryImagesTableFilterComposer
    extends Composer<_$AppDatabase, $DiaryImagesTable> {
  $$DiaryImagesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get path => $composableBuilder(
      column: $table.path, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  $$DiaryEntriesTableFilterComposer get entryId {
    final $$DiaryEntriesTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.entryId,
        referencedTable: $db.diaryEntries,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DiaryEntriesTableFilterComposer(
              $db: $db,
              $table: $db.diaryEntries,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$DiaryImagesTableOrderingComposer
    extends Composer<_$AppDatabase, $DiaryImagesTable> {
  $$DiaryImagesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get path => $composableBuilder(
      column: $table.path, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  $$DiaryEntriesTableOrderingComposer get entryId {
    final $$DiaryEntriesTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.entryId,
        referencedTable: $db.diaryEntries,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DiaryEntriesTableOrderingComposer(
              $db: $db,
              $table: $db.diaryEntries,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$DiaryImagesTableAnnotationComposer
    extends Composer<_$AppDatabase, $DiaryImagesTable> {
  $$DiaryImagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get path =>
      $composableBuilder(column: $table.path, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  $$DiaryEntriesTableAnnotationComposer get entryId {
    final $$DiaryEntriesTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.entryId,
        referencedTable: $db.diaryEntries,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$DiaryEntriesTableAnnotationComposer(
              $db: $db,
              $table: $db.diaryEntries,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$DiaryImagesTableTableManager extends RootTableManager<
    _$AppDatabase,
    $DiaryImagesTable,
    DiaryImage,
    $$DiaryImagesTableFilterComposer,
    $$DiaryImagesTableOrderingComposer,
    $$DiaryImagesTableAnnotationComposer,
    $$DiaryImagesTableCreateCompanionBuilder,
    $$DiaryImagesTableUpdateCompanionBuilder,
    (DiaryImage, $$DiaryImagesTableReferences),
    DiaryImage,
    PrefetchHooks Function({bool entryId})> {
  $$DiaryImagesTableTableManager(_$AppDatabase db, $DiaryImagesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DiaryImagesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DiaryImagesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DiaryImagesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<int> entryId = const Value.absent(),
            Value<String> path = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
          }) =>
              DiaryImagesCompanion(
            id: id,
            entryId: entryId,
            path: path,
            createdAt: createdAt,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required int entryId,
            required String path,
            required DateTime createdAt,
          }) =>
              DiaryImagesCompanion.insert(
            id: id,
            entryId: entryId,
            path: path,
            createdAt: createdAt,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$DiaryImagesTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({entryId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (entryId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.entryId,
                    referencedTable:
                        $$DiaryImagesTableReferences._entryIdTable(db),
                    referencedColumn:
                        $$DiaryImagesTableReferences._entryIdTable(db).id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ));
}

typedef $$DiaryImagesTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $DiaryImagesTable,
    DiaryImage,
    $$DiaryImagesTableFilterComposer,
    $$DiaryImagesTableOrderingComposer,
    $$DiaryImagesTableAnnotationComposer,
    $$DiaryImagesTableCreateCompanionBuilder,
    $$DiaryImagesTableUpdateCompanionBuilder,
    (DiaryImage, $$DiaryImagesTableReferences),
    DiaryImage,
    PrefetchHooks Function({bool entryId})>;
typedef $$AppSettingsTableCreateCompanionBuilder = AppSettingsCompanion
    Function({
  required String key,
  required String value,
  Value<int> rowid,
});
typedef $$AppSettingsTableUpdateCompanionBuilder = AppSettingsCompanion
    Function({
  Value<String> key,
  Value<String> value,
  Value<int> rowid,
});

class $$AppSettingsTableFilterComposer
    extends Composer<_$AppDatabase, $AppSettingsTable> {
  $$AppSettingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
      column: $table.key, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get value => $composableBuilder(
      column: $table.value, builder: (column) => ColumnFilters(column));
}

class $$AppSettingsTableOrderingComposer
    extends Composer<_$AppDatabase, $AppSettingsTable> {
  $$AppSettingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
      column: $table.key, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get value => $composableBuilder(
      column: $table.value, builder: (column) => ColumnOrderings(column));
}

class $$AppSettingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AppSettingsTable> {
  $$AppSettingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$AppSettingsTableTableManager extends RootTableManager<
    _$AppDatabase,
    $AppSettingsTable,
    AppSetting,
    $$AppSettingsTableFilterComposer,
    $$AppSettingsTableOrderingComposer,
    $$AppSettingsTableAnnotationComposer,
    $$AppSettingsTableCreateCompanionBuilder,
    $$AppSettingsTableUpdateCompanionBuilder,
    (AppSetting, BaseReferences<_$AppDatabase, $AppSettingsTable, AppSetting>),
    AppSetting,
    PrefetchHooks Function()> {
  $$AppSettingsTableTableManager(_$AppDatabase db, $AppSettingsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AppSettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AppSettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AppSettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              AppSettingsCompanion(
            key: key,
            value: value,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String key,
            required String value,
            Value<int> rowid = const Value.absent(),
          }) =>
              AppSettingsCompanion.insert(
            key: key,
            value: value,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$AppSettingsTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $AppSettingsTable,
    AppSetting,
    $$AppSettingsTableFilterComposer,
    $$AppSettingsTableOrderingComposer,
    $$AppSettingsTableAnnotationComposer,
    $$AppSettingsTableCreateCompanionBuilder,
    $$AppSettingsTableUpdateCompanionBuilder,
    (AppSetting, BaseReferences<_$AppDatabase, $AppSettingsTable, AppSetting>),
    AppSetting,
    PrefetchHooks Function()>;
typedef $$PluginRegistryTableCreateCompanionBuilder = PluginRegistryCompanion
    Function({
  required String id,
  required String name,
  required String version,
  Value<String> author,
  Value<String> description,
  required String entryPath,
  Value<bool> enabled,
  required DateTime installedAt,
  Value<int> rowid,
});
typedef $$PluginRegistryTableUpdateCompanionBuilder = PluginRegistryCompanion
    Function({
  Value<String> id,
  Value<String> name,
  Value<String> version,
  Value<String> author,
  Value<String> description,
  Value<String> entryPath,
  Value<bool> enabled,
  Value<DateTime> installedAt,
  Value<int> rowid,
});

final class $$PluginRegistryTableReferences extends BaseReferences<
    _$AppDatabase, $PluginRegistryTable, PluginRegistryData> {
  $$PluginRegistryTableReferences(
      super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$PluginPermissionsTable, List<PluginPermission>>
      _pluginPermissionsRefsTable(_$AppDatabase db) =>
          MultiTypedResultKey.fromTable(db.pluginPermissions,
              aliasName: $_aliasNameGenerator(
                  db.pluginRegistry.id, db.pluginPermissions.pluginId));

  $$PluginPermissionsTableProcessedTableManager get pluginPermissionsRefs {
    final manager =
        $$PluginPermissionsTableTableManager($_db, $_db.pluginPermissions)
            .filter((f) => f.pluginId.id($_item.id));

    final cache =
        $_typedResult.readTableOrNull(_pluginPermissionsRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$PluginStorageTable, List<PluginStorageData>>
      _pluginStorageRefsTable(_$AppDatabase db) =>
          MultiTypedResultKey.fromTable(db.pluginStorage,
              aliasName: $_aliasNameGenerator(
                  db.pluginRegistry.id, db.pluginStorage.pluginId));

  $$PluginStorageTableProcessedTableManager get pluginStorageRefs {
    final manager = $$PluginStorageTableTableManager($_db, $_db.pluginStorage)
        .filter((f) => f.pluginId.id($_item.id));

    final cache = $_typedResult.readTableOrNull(_pluginStorageRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$PluginRegistryTableFilterComposer
    extends Composer<_$AppDatabase, $PluginRegistryTable> {
  $$PluginRegistryTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get version => $composableBuilder(
      column: $table.version, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get author => $composableBuilder(
      column: $table.author, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get entryPath => $composableBuilder(
      column: $table.entryPath, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get enabled => $composableBuilder(
      column: $table.enabled, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get installedAt => $composableBuilder(
      column: $table.installedAt, builder: (column) => ColumnFilters(column));

  Expression<bool> pluginPermissionsRefs(
      Expression<bool> Function($$PluginPermissionsTableFilterComposer f) f) {
    final $$PluginPermissionsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.pluginPermissions,
        getReferencedColumn: (t) => t.pluginId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$PluginPermissionsTableFilterComposer(
              $db: $db,
              $table: $db.pluginPermissions,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<bool> pluginStorageRefs(
      Expression<bool> Function($$PluginStorageTableFilterComposer f) f) {
    final $$PluginStorageTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.pluginStorage,
        getReferencedColumn: (t) => t.pluginId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$PluginStorageTableFilterComposer(
              $db: $db,
              $table: $db.pluginStorage,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$PluginRegistryTableOrderingComposer
    extends Composer<_$AppDatabase, $PluginRegistryTable> {
  $$PluginRegistryTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get version => $composableBuilder(
      column: $table.version, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get author => $composableBuilder(
      column: $table.author, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get entryPath => $composableBuilder(
      column: $table.entryPath, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get enabled => $composableBuilder(
      column: $table.enabled, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get installedAt => $composableBuilder(
      column: $table.installedAt, builder: (column) => ColumnOrderings(column));
}

class $$PluginRegistryTableAnnotationComposer
    extends Composer<_$AppDatabase, $PluginRegistryTable> {
  $$PluginRegistryTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);

  GeneratedColumn<String> get author =>
      $composableBuilder(column: $table.author, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
      column: $table.description, builder: (column) => column);

  GeneratedColumn<String> get entryPath =>
      $composableBuilder(column: $table.entryPath, builder: (column) => column);

  GeneratedColumn<bool> get enabled =>
      $composableBuilder(column: $table.enabled, builder: (column) => column);

  GeneratedColumn<DateTime> get installedAt => $composableBuilder(
      column: $table.installedAt, builder: (column) => column);

  Expression<T> pluginPermissionsRefs<T extends Object>(
      Expression<T> Function($$PluginPermissionsTableAnnotationComposer a) f) {
    final $$PluginPermissionsTableAnnotationComposer composer =
        $composerBuilder(
            composer: this,
            getCurrentColumn: (t) => t.id,
            referencedTable: $db.pluginPermissions,
            getReferencedColumn: (t) => t.pluginId,
            builder: (joinBuilder,
                    {$addJoinBuilderToRootComposer,
                    $removeJoinBuilderFromRootComposer}) =>
                $$PluginPermissionsTableAnnotationComposer(
                  $db: $db,
                  $table: $db.pluginPermissions,
                  $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                  joinBuilder: joinBuilder,
                  $removeJoinBuilderFromRootComposer:
                      $removeJoinBuilderFromRootComposer,
                ));
    return f(composer);
  }

  Expression<T> pluginStorageRefs<T extends Object>(
      Expression<T> Function($$PluginStorageTableAnnotationComposer a) f) {
    final $$PluginStorageTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.pluginStorage,
        getReferencedColumn: (t) => t.pluginId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$PluginStorageTableAnnotationComposer(
              $db: $db,
              $table: $db.pluginStorage,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$PluginRegistryTableTableManager extends RootTableManager<
    _$AppDatabase,
    $PluginRegistryTable,
    PluginRegistryData,
    $$PluginRegistryTableFilterComposer,
    $$PluginRegistryTableOrderingComposer,
    $$PluginRegistryTableAnnotationComposer,
    $$PluginRegistryTableCreateCompanionBuilder,
    $$PluginRegistryTableUpdateCompanionBuilder,
    (PluginRegistryData, $$PluginRegistryTableReferences),
    PluginRegistryData,
    PrefetchHooks Function(
        {bool pluginPermissionsRefs, bool pluginStorageRefs})> {
  $$PluginRegistryTableTableManager(
      _$AppDatabase db, $PluginRegistryTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PluginRegistryTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PluginRegistryTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PluginRegistryTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> id = const Value.absent(),
            Value<String> name = const Value.absent(),
            Value<String> version = const Value.absent(),
            Value<String> author = const Value.absent(),
            Value<String> description = const Value.absent(),
            Value<String> entryPath = const Value.absent(),
            Value<bool> enabled = const Value.absent(),
            Value<DateTime> installedAt = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              PluginRegistryCompanion(
            id: id,
            name: name,
            version: version,
            author: author,
            description: description,
            entryPath: entryPath,
            enabled: enabled,
            installedAt: installedAt,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String id,
            required String name,
            required String version,
            Value<String> author = const Value.absent(),
            Value<String> description = const Value.absent(),
            required String entryPath,
            Value<bool> enabled = const Value.absent(),
            required DateTime installedAt,
            Value<int> rowid = const Value.absent(),
          }) =>
              PluginRegistryCompanion.insert(
            id: id,
            name: name,
            version: version,
            author: author,
            description: description,
            entryPath: entryPath,
            enabled: enabled,
            installedAt: installedAt,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$PluginRegistryTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: (
              {pluginPermissionsRefs = false, pluginStorageRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (pluginPermissionsRefs) db.pluginPermissions,
                if (pluginStorageRefs) db.pluginStorage
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (pluginPermissionsRefs)
                    await $_getPrefetchedData(
                        currentTable: table,
                        referencedTable: $$PluginRegistryTableReferences
                            ._pluginPermissionsRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$PluginRegistryTableReferences(db, table, p0)
                                .pluginPermissionsRefs,
                        referencedItemsForCurrentItem: (item,
                                referencedItems) =>
                            referencedItems.where((e) => e.pluginId == item.id),
                        typedResults: items),
                  if (pluginStorageRefs)
                    await $_getPrefetchedData(
                        currentTable: table,
                        referencedTable: $$PluginRegistryTableReferences
                            ._pluginStorageRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$PluginRegistryTableReferences(db, table, p0)
                                .pluginStorageRefs,
                        referencedItemsForCurrentItem: (item,
                                referencedItems) =>
                            referencedItems.where((e) => e.pluginId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
        ));
}

typedef $$PluginRegistryTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $PluginRegistryTable,
    PluginRegistryData,
    $$PluginRegistryTableFilterComposer,
    $$PluginRegistryTableOrderingComposer,
    $$PluginRegistryTableAnnotationComposer,
    $$PluginRegistryTableCreateCompanionBuilder,
    $$PluginRegistryTableUpdateCompanionBuilder,
    (PluginRegistryData, $$PluginRegistryTableReferences),
    PluginRegistryData,
    PrefetchHooks Function(
        {bool pluginPermissionsRefs, bool pluginStorageRefs})>;
typedef $$PluginPermissionsTableCreateCompanionBuilder
    = PluginPermissionsCompanion Function({
  required String pluginId,
  required String permission,
  Value<bool> granted,
  Value<int> rowid,
});
typedef $$PluginPermissionsTableUpdateCompanionBuilder
    = PluginPermissionsCompanion Function({
  Value<String> pluginId,
  Value<String> permission,
  Value<bool> granted,
  Value<int> rowid,
});

final class $$PluginPermissionsTableReferences extends BaseReferences<
    _$AppDatabase, $PluginPermissionsTable, PluginPermission> {
  $$PluginPermissionsTableReferences(
      super.$_db, super.$_table, super.$_typedResult);

  static $PluginRegistryTable _pluginIdTable(_$AppDatabase db) =>
      db.pluginRegistry.createAlias($_aliasNameGenerator(
          db.pluginPermissions.pluginId, db.pluginRegistry.id));

  $$PluginRegistryTableProcessedTableManager get pluginId {
    final manager = $$PluginRegistryTableTableManager($_db, $_db.pluginRegistry)
        .filter((f) => f.id($_item.pluginId));
    final item = $_typedResult.readTableOrNull(_pluginIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$PluginPermissionsTableFilterComposer
    extends Composer<_$AppDatabase, $PluginPermissionsTable> {
  $$PluginPermissionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get permission => $composableBuilder(
      column: $table.permission, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get granted => $composableBuilder(
      column: $table.granted, builder: (column) => ColumnFilters(column));

  $$PluginRegistryTableFilterComposer get pluginId {
    final $$PluginRegistryTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.pluginId,
        referencedTable: $db.pluginRegistry,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$PluginRegistryTableFilterComposer(
              $db: $db,
              $table: $db.pluginRegistry,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$PluginPermissionsTableOrderingComposer
    extends Composer<_$AppDatabase, $PluginPermissionsTable> {
  $$PluginPermissionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get permission => $composableBuilder(
      column: $table.permission, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get granted => $composableBuilder(
      column: $table.granted, builder: (column) => ColumnOrderings(column));

  $$PluginRegistryTableOrderingComposer get pluginId {
    final $$PluginRegistryTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.pluginId,
        referencedTable: $db.pluginRegistry,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$PluginRegistryTableOrderingComposer(
              $db: $db,
              $table: $db.pluginRegistry,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$PluginPermissionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $PluginPermissionsTable> {
  $$PluginPermissionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get permission => $composableBuilder(
      column: $table.permission, builder: (column) => column);

  GeneratedColumn<bool> get granted =>
      $composableBuilder(column: $table.granted, builder: (column) => column);

  $$PluginRegistryTableAnnotationComposer get pluginId {
    final $$PluginRegistryTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.pluginId,
        referencedTable: $db.pluginRegistry,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$PluginRegistryTableAnnotationComposer(
              $db: $db,
              $table: $db.pluginRegistry,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$PluginPermissionsTableTableManager extends RootTableManager<
    _$AppDatabase,
    $PluginPermissionsTable,
    PluginPermission,
    $$PluginPermissionsTableFilterComposer,
    $$PluginPermissionsTableOrderingComposer,
    $$PluginPermissionsTableAnnotationComposer,
    $$PluginPermissionsTableCreateCompanionBuilder,
    $$PluginPermissionsTableUpdateCompanionBuilder,
    (PluginPermission, $$PluginPermissionsTableReferences),
    PluginPermission,
    PrefetchHooks Function({bool pluginId})> {
  $$PluginPermissionsTableTableManager(
      _$AppDatabase db, $PluginPermissionsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PluginPermissionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PluginPermissionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PluginPermissionsTableAnnotationComposer(
                  $db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> pluginId = const Value.absent(),
            Value<String> permission = const Value.absent(),
            Value<bool> granted = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              PluginPermissionsCompanion(
            pluginId: pluginId,
            permission: permission,
            granted: granted,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String pluginId,
            required String permission,
            Value<bool> granted = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              PluginPermissionsCompanion.insert(
            pluginId: pluginId,
            permission: permission,
            granted: granted,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$PluginPermissionsTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({pluginId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (pluginId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.pluginId,
                    referencedTable:
                        $$PluginPermissionsTableReferences._pluginIdTable(db),
                    referencedColumn: $$PluginPermissionsTableReferences
                        ._pluginIdTable(db)
                        .id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ));
}

typedef $$PluginPermissionsTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $PluginPermissionsTable,
    PluginPermission,
    $$PluginPermissionsTableFilterComposer,
    $$PluginPermissionsTableOrderingComposer,
    $$PluginPermissionsTableAnnotationComposer,
    $$PluginPermissionsTableCreateCompanionBuilder,
    $$PluginPermissionsTableUpdateCompanionBuilder,
    (PluginPermission, $$PluginPermissionsTableReferences),
    PluginPermission,
    PrefetchHooks Function({bool pluginId})>;
typedef $$PluginStorageTableCreateCompanionBuilder = PluginStorageCompanion
    Function({
  required String pluginId,
  required String key,
  required String value,
  Value<int> rowid,
});
typedef $$PluginStorageTableUpdateCompanionBuilder = PluginStorageCompanion
    Function({
  Value<String> pluginId,
  Value<String> key,
  Value<String> value,
  Value<int> rowid,
});

final class $$PluginStorageTableReferences extends BaseReferences<_$AppDatabase,
    $PluginStorageTable, PluginStorageData> {
  $$PluginStorageTableReferences(
      super.$_db, super.$_table, super.$_typedResult);

  static $PluginRegistryTable _pluginIdTable(_$AppDatabase db) =>
      db.pluginRegistry.createAlias($_aliasNameGenerator(
          db.pluginStorage.pluginId, db.pluginRegistry.id));

  $$PluginRegistryTableProcessedTableManager get pluginId {
    final manager = $$PluginRegistryTableTableManager($_db, $_db.pluginRegistry)
        .filter((f) => f.id($_item.pluginId));
    final item = $_typedResult.readTableOrNull(_pluginIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$PluginStorageTableFilterComposer
    extends Composer<_$AppDatabase, $PluginStorageTable> {
  $$PluginStorageTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
      column: $table.key, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get value => $composableBuilder(
      column: $table.value, builder: (column) => ColumnFilters(column));

  $$PluginRegistryTableFilterComposer get pluginId {
    final $$PluginRegistryTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.pluginId,
        referencedTable: $db.pluginRegistry,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$PluginRegistryTableFilterComposer(
              $db: $db,
              $table: $db.pluginRegistry,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$PluginStorageTableOrderingComposer
    extends Composer<_$AppDatabase, $PluginStorageTable> {
  $$PluginStorageTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
      column: $table.key, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get value => $composableBuilder(
      column: $table.value, builder: (column) => ColumnOrderings(column));

  $$PluginRegistryTableOrderingComposer get pluginId {
    final $$PluginRegistryTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.pluginId,
        referencedTable: $db.pluginRegistry,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$PluginRegistryTableOrderingComposer(
              $db: $db,
              $table: $db.pluginRegistry,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$PluginStorageTableAnnotationComposer
    extends Composer<_$AppDatabase, $PluginStorageTable> {
  $$PluginStorageTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);

  $$PluginRegistryTableAnnotationComposer get pluginId {
    final $$PluginRegistryTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.pluginId,
        referencedTable: $db.pluginRegistry,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$PluginRegistryTableAnnotationComposer(
              $db: $db,
              $table: $db.pluginRegistry,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$PluginStorageTableTableManager extends RootTableManager<
    _$AppDatabase,
    $PluginStorageTable,
    PluginStorageData,
    $$PluginStorageTableFilterComposer,
    $$PluginStorageTableOrderingComposer,
    $$PluginStorageTableAnnotationComposer,
    $$PluginStorageTableCreateCompanionBuilder,
    $$PluginStorageTableUpdateCompanionBuilder,
    (PluginStorageData, $$PluginStorageTableReferences),
    PluginStorageData,
    PrefetchHooks Function({bool pluginId})> {
  $$PluginStorageTableTableManager(_$AppDatabase db, $PluginStorageTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PluginStorageTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PluginStorageTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PluginStorageTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> pluginId = const Value.absent(),
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              PluginStorageCompanion(
            pluginId: pluginId,
            key: key,
            value: value,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required String pluginId,
            required String key,
            required String value,
            Value<int> rowid = const Value.absent(),
          }) =>
              PluginStorageCompanion.insert(
            pluginId: pluginId,
            key: key,
            value: value,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$PluginStorageTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({pluginId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (pluginId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.pluginId,
                    referencedTable:
                        $$PluginStorageTableReferences._pluginIdTable(db),
                    referencedColumn:
                        $$PluginStorageTableReferences._pluginIdTable(db).id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ));
}

typedef $$PluginStorageTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $PluginStorageTable,
    PluginStorageData,
    $$PluginStorageTableFilterComposer,
    $$PluginStorageTableOrderingComposer,
    $$PluginStorageTableAnnotationComposer,
    $$PluginStorageTableCreateCompanionBuilder,
    $$PluginStorageTableUpdateCompanionBuilder,
    (PluginStorageData, $$PluginStorageTableReferences),
    PluginStorageData,
    PrefetchHooks Function({bool pluginId})>;
typedef $$TimeCapsulesTableCreateCompanionBuilder = TimeCapsulesCompanion
    Function({
  Value<int> id,
  Value<String> title,
  required String content,
  required DateTime openDate,
  required DateTime createdAt,
  Value<bool> isOpened,
});
typedef $$TimeCapsulesTableUpdateCompanionBuilder = TimeCapsulesCompanion
    Function({
  Value<int> id,
  Value<String> title,
  Value<String> content,
  Value<DateTime> openDate,
  Value<DateTime> createdAt,
  Value<bool> isOpened,
});

class $$TimeCapsulesTableFilterComposer
    extends Composer<_$AppDatabase, $TimeCapsulesTable> {
  $$TimeCapsulesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get content => $composableBuilder(
      column: $table.content, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get openDate => $composableBuilder(
      column: $table.openDate, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get isOpened => $composableBuilder(
      column: $table.isOpened, builder: (column) => ColumnFilters(column));
}

class $$TimeCapsulesTableOrderingComposer
    extends Composer<_$AppDatabase, $TimeCapsulesTable> {
  $$TimeCapsulesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get title => $composableBuilder(
      column: $table.title, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get content => $composableBuilder(
      column: $table.content, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get openDate => $composableBuilder(
      column: $table.openDate, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get isOpened => $composableBuilder(
      column: $table.isOpened, builder: (column) => ColumnOrderings(column));
}

class $$TimeCapsulesTableAnnotationComposer
    extends Composer<_$AppDatabase, $TimeCapsulesTable> {
  $$TimeCapsulesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<DateTime> get openDate =>
      $composableBuilder(column: $table.openDate, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<bool> get isOpened =>
      $composableBuilder(column: $table.isOpened, builder: (column) => column);
}

class $$TimeCapsulesTableTableManager extends RootTableManager<
    _$AppDatabase,
    $TimeCapsulesTable,
    TimeCapsule,
    $$TimeCapsulesTableFilterComposer,
    $$TimeCapsulesTableOrderingComposer,
    $$TimeCapsulesTableAnnotationComposer,
    $$TimeCapsulesTableCreateCompanionBuilder,
    $$TimeCapsulesTableUpdateCompanionBuilder,
    (
      TimeCapsule,
      BaseReferences<_$AppDatabase, $TimeCapsulesTable, TimeCapsule>
    ),
    TimeCapsule,
    PrefetchHooks Function()> {
  $$TimeCapsulesTableTableManager(_$AppDatabase db, $TimeCapsulesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TimeCapsulesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TimeCapsulesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TimeCapsulesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> title = const Value.absent(),
            Value<String> content = const Value.absent(),
            Value<DateTime> openDate = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<bool> isOpened = const Value.absent(),
          }) =>
              TimeCapsulesCompanion(
            id: id,
            title: title,
            content: content,
            openDate: openDate,
            createdAt: createdAt,
            isOpened: isOpened,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> title = const Value.absent(),
            required String content,
            required DateTime openDate,
            required DateTime createdAt,
            Value<bool> isOpened = const Value.absent(),
          }) =>
              TimeCapsulesCompanion.insert(
            id: id,
            title: title,
            content: content,
            openDate: openDate,
            createdAt: createdAt,
            isOpened: isOpened,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$TimeCapsulesTableProcessedTableManager = ProcessedTableManager<
    _$AppDatabase,
    $TimeCapsulesTable,
    TimeCapsule,
    $$TimeCapsulesTableFilterComposer,
    $$TimeCapsulesTableOrderingComposer,
    $$TimeCapsulesTableAnnotationComposer,
    $$TimeCapsulesTableCreateCompanionBuilder,
    $$TimeCapsulesTableUpdateCompanionBuilder,
    (
      TimeCapsule,
      BaseReferences<_$AppDatabase, $TimeCapsulesTable, TimeCapsule>
    ),
    TimeCapsule,
    PrefetchHooks Function()>;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$DiaryEntriesTableTableManager get diaryEntries =>
      $$DiaryEntriesTableTableManager(_db, _db.diaryEntries);
  $$DailyMoodsTableTableManager get dailyMoods =>
      $$DailyMoodsTableTableManager(_db, _db.dailyMoods);
  $$MoodTypesTableTableManager get moodTypes =>
      $$MoodTypesTableTableManager(_db, _db.moodTypes);
  $$DiaryTagsTableTableManager get diaryTags =>
      $$DiaryTagsTableTableManager(_db, _db.diaryTags);
  $$DiaryEntryTagsTableTableManager get diaryEntryTags =>
      $$DiaryEntryTagsTableTableManager(_db, _db.diaryEntryTags);
  $$DiaryImagesTableTableManager get diaryImages =>
      $$DiaryImagesTableTableManager(_db, _db.diaryImages);
  $$AppSettingsTableTableManager get appSettings =>
      $$AppSettingsTableTableManager(_db, _db.appSettings);
  $$PluginRegistryTableTableManager get pluginRegistry =>
      $$PluginRegistryTableTableManager(_db, _db.pluginRegistry);
  $$PluginPermissionsTableTableManager get pluginPermissions =>
      $$PluginPermissionsTableTableManager(_db, _db.pluginPermissions);
  $$PluginStorageTableTableManager get pluginStorage =>
      $$PluginStorageTableTableManager(_db, _db.pluginStorage);
  $$TimeCapsulesTableTableManager get timeCapsules =>
      $$TimeCapsulesTableTableManager(_db, _db.timeCapsules);
}

mixin _$DiaryDaoMixin on DatabaseAccessor<AppDatabase> {
  $DiaryEntriesTable get diaryEntries => attachedDatabase.diaryEntries;
  $DiaryTagsTable get diaryTags => attachedDatabase.diaryTags;
  $DiaryEntryTagsTable get diaryEntryTags => attachedDatabase.diaryEntryTags;
  $DiaryImagesTable get diaryImages => attachedDatabase.diaryImages;
}
mixin _$MoodDaoMixin on DatabaseAccessor<AppDatabase> {
  $DailyMoodsTable get dailyMoods => attachedDatabase.dailyMoods;
  $MoodTypesTable get moodTypes => attachedDatabase.moodTypes;
}
mixin _$TagDaoMixin on DatabaseAccessor<AppDatabase> {
  $DiaryTagsTable get diaryTags => attachedDatabase.diaryTags;
}
mixin _$SettingsDaoMixin on DatabaseAccessor<AppDatabase> {
  $AppSettingsTable get appSettings => attachedDatabase.appSettings;
}
mixin _$PluginDaoMixin on DatabaseAccessor<AppDatabase> {
  $PluginRegistryTable get pluginRegistry => attachedDatabase.pluginRegistry;
  $PluginPermissionsTable get pluginPermissions =>
      attachedDatabase.pluginPermissions;
  $PluginStorageTable get pluginStorage => attachedDatabase.pluginStorage;
}
mixin _$CapsuleDaoMixin on DatabaseAccessor<AppDatabase> {
  $TimeCapsulesTable get timeCapsules => attachedDatabase.timeCapsules;
}
