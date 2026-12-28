// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $WorkspacesTable extends Workspaces
    with TableInfo<$WorkspacesTable, WorkspaceRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $WorkspacesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(
      minTextLength: 1,
      maxTextLength: 120,
    ),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _deploymentMeta = const VerificationMeta(
    'deployment',
  );
  @override
  late final GeneratedColumn<String> deployment = GeneratedColumn<String>(
    'deployment',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _locationMeta = const VerificationMeta(
    'location',
  );
  @override
  late final GeneratedColumn<String> location = GeneratedColumn<String>(
    'location',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastUsedAtMeta = const VerificationMeta(
    'lastUsedAt',
  );
  @override
  late final GeneratedColumn<int> lastUsedAt = GeneratedColumn<int>(
    'last_used_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isDemoMeta = const VerificationMeta('isDemo');
  @override
  late final GeneratedColumn<bool> isDemo = GeneratedColumn<bool>(
    'is_demo',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_demo" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    description,
    deployment,
    location,
    status,
    createdAt,
    lastUsedAt,
    isDemo,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'workspaces';
  @override
  VerificationContext validateIntegrity(
    Insertable<WorkspaceRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    if (data.containsKey('deployment')) {
      context.handle(
        _deploymentMeta,
        deployment.isAcceptableOrUnknown(data['deployment']!, _deploymentMeta),
      );
    } else if (isInserting) {
      context.missing(_deploymentMeta);
    }
    if (data.containsKey('location')) {
      context.handle(
        _locationMeta,
        location.isAcceptableOrUnknown(data['location']!, _locationMeta),
      );
    } else if (isInserting) {
      context.missing(_locationMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('last_used_at')) {
      context.handle(
        _lastUsedAtMeta,
        lastUsedAt.isAcceptableOrUnknown(
          data['last_used_at']!,
          _lastUsedAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_lastUsedAtMeta);
    }
    if (data.containsKey('is_demo')) {
      context.handle(
        _isDemoMeta,
        isDemo.isAcceptableOrUnknown(data['is_demo']!, _isDemoMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  WorkspaceRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return WorkspaceRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      ),
      deployment: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}deployment'],
      )!,
      location: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}location'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      lastUsedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_used_at'],
      )!,
      isDemo: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_demo'],
      )!,
    );
  }

  @override
  $WorkspacesTable createAlias(String alias) {
    return $WorkspacesTable(attachedDatabase, alias);
  }
}

class WorkspaceRow extends DataClass implements Insertable<WorkspaceRow> {
  final String id;
  final String name;
  final String? description;
  final String deployment;
  final String location;
  final String status;
  final int createdAt;
  final int lastUsedAt;
  final bool isDemo;
  const WorkspaceRow({
    required this.id,
    required this.name,
    this.description,
    required this.deployment,
    required this.location,
    required this.status,
    required this.createdAt,
    required this.lastUsedAt,
    required this.isDemo,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || description != null) {
      map['description'] = Variable<String>(description);
    }
    map['deployment'] = Variable<String>(deployment);
    map['location'] = Variable<String>(location);
    map['status'] = Variable<String>(status);
    map['created_at'] = Variable<int>(createdAt);
    map['last_used_at'] = Variable<int>(lastUsedAt);
    map['is_demo'] = Variable<bool>(isDemo);
    return map;
  }

  WorkspacesCompanion toCompanion(bool nullToAbsent) {
    return WorkspacesCompanion(
      id: Value(id),
      name: Value(name),
      description: description == null && nullToAbsent
          ? const Value.absent()
          : Value(description),
      deployment: Value(deployment),
      location: Value(location),
      status: Value(status),
      createdAt: Value(createdAt),
      lastUsedAt: Value(lastUsedAt),
      isDemo: Value(isDemo),
    );
  }

  factory WorkspaceRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return WorkspaceRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      description: serializer.fromJson<String?>(json['description']),
      deployment: serializer.fromJson<String>(json['deployment']),
      location: serializer.fromJson<String>(json['location']),
      status: serializer.fromJson<String>(json['status']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      lastUsedAt: serializer.fromJson<int>(json['lastUsedAt']),
      isDemo: serializer.fromJson<bool>(json['isDemo']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'name': serializer.toJson<String>(name),
      'description': serializer.toJson<String?>(description),
      'deployment': serializer.toJson<String>(deployment),
      'location': serializer.toJson<String>(location),
      'status': serializer.toJson<String>(status),
      'createdAt': serializer.toJson<int>(createdAt),
      'lastUsedAt': serializer.toJson<int>(lastUsedAt),
      'isDemo': serializer.toJson<bool>(isDemo),
    };
  }

  WorkspaceRow copyWith({
    String? id,
    String? name,
    Value<String?> description = const Value.absent(),
    String? deployment,
    String? location,
    String? status,
    int? createdAt,
    int? lastUsedAt,
    bool? isDemo,
  }) => WorkspaceRow(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description.present ? description.value : this.description,
    deployment: deployment ?? this.deployment,
    location: location ?? this.location,
    status: status ?? this.status,
    createdAt: createdAt ?? this.createdAt,
    lastUsedAt: lastUsedAt ?? this.lastUsedAt,
    isDemo: isDemo ?? this.isDemo,
  );
  WorkspaceRow copyWithCompanion(WorkspacesCompanion data) {
    return WorkspaceRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      description: data.description.present
          ? data.description.value
          : this.description,
      deployment: data.deployment.present
          ? data.deployment.value
          : this.deployment,
      location: data.location.present ? data.location.value : this.location,
      status: data.status.present ? data.status.value : this.status,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      lastUsedAt: data.lastUsedAt.present
          ? data.lastUsedAt.value
          : this.lastUsedAt,
      isDemo: data.isDemo.present ? data.isDemo.value : this.isDemo,
    );
  }

  @override
  String toString() {
    return (StringBuffer('WorkspaceRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('description: $description, ')
          ..write('deployment: $deployment, ')
          ..write('location: $location, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('lastUsedAt: $lastUsedAt, ')
          ..write('isDemo: $isDemo')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    description,
    deployment,
    location,
    status,
    createdAt,
    lastUsedAt,
    isDemo,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is WorkspaceRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.description == this.description &&
          other.deployment == this.deployment &&
          other.location == this.location &&
          other.status == this.status &&
          other.createdAt == this.createdAt &&
          other.lastUsedAt == this.lastUsedAt &&
          other.isDemo == this.isDemo);
}

class WorkspacesCompanion extends UpdateCompanion<WorkspaceRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<String?> description;
  final Value<String> deployment;
  final Value<String> location;
  final Value<String> status;
  final Value<int> createdAt;
  final Value<int> lastUsedAt;
  final Value<bool> isDemo;
  final Value<int> rowid;
  const WorkspacesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.description = const Value.absent(),
    this.deployment = const Value.absent(),
    this.location = const Value.absent(),
    this.status = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.lastUsedAt = const Value.absent(),
    this.isDemo = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  WorkspacesCompanion.insert({
    required String id,
    required String name,
    this.description = const Value.absent(),
    required String deployment,
    required String location,
    required String status,
    required int createdAt,
    required int lastUsedAt,
    this.isDemo = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       deployment = Value(deployment),
       location = Value(location),
       status = Value(status),
       createdAt = Value(createdAt),
       lastUsedAt = Value(lastUsedAt);
  static Insertable<WorkspaceRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? description,
    Expression<String>? deployment,
    Expression<String>? location,
    Expression<String>? status,
    Expression<int>? createdAt,
    Expression<int>? lastUsedAt,
    Expression<bool>? isDemo,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (description != null) 'description': description,
      if (deployment != null) 'deployment': deployment,
      if (location != null) 'location': location,
      if (status != null) 'status': status,
      if (createdAt != null) 'created_at': createdAt,
      if (lastUsedAt != null) 'last_used_at': lastUsedAt,
      if (isDemo != null) 'is_demo': isDemo,
      if (rowid != null) 'rowid': rowid,
    });
  }

  WorkspacesCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String?>? description,
    Value<String>? deployment,
    Value<String>? location,
    Value<String>? status,
    Value<int>? createdAt,
    Value<int>? lastUsedAt,
    Value<bool>? isDemo,
    Value<int>? rowid,
  }) {
    return WorkspacesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      deployment: deployment ?? this.deployment,
      location: location ?? this.location,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      lastUsedAt: lastUsedAt ?? this.lastUsedAt,
      isDemo: isDemo ?? this.isDemo,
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
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (deployment.present) {
      map['deployment'] = Variable<String>(deployment.value);
    }
    if (location.present) {
      map['location'] = Variable<String>(location.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (lastUsedAt.present) {
      map['last_used_at'] = Variable<int>(lastUsedAt.value);
    }
    if (isDemo.present) {
      map['is_demo'] = Variable<bool>(isDemo.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('WorkspacesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('description: $description, ')
          ..write('deployment: $deployment, ')
          ..write('location: $location, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('lastUsedAt: $lastUsedAt, ')
          ..write('isDemo: $isDemo, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $RegistryMetaTable extends RegistryMeta
    with TableInfo<$RegistryMetaTable, RegistryMetaRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $RegistryMetaTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'registry_meta';
  @override
  VerificationContext validateIntegrity(
    Insertable<RegistryMetaRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  RegistryMetaRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return RegistryMetaRow(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $RegistryMetaTable createAlias(String alias) {
    return $RegistryMetaTable(attachedDatabase, alias);
  }
}

class RegistryMetaRow extends DataClass implements Insertable<RegistryMetaRow> {
  final String key;
  final String value;
  const RegistryMetaRow({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  RegistryMetaCompanion toCompanion(bool nullToAbsent) {
    return RegistryMetaCompanion(key: Value(key), value: Value(value));
  }

  factory RegistryMetaRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return RegistryMetaRow(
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

  RegistryMetaRow copyWith({String? key, String? value}) =>
      RegistryMetaRow(key: key ?? this.key, value: value ?? this.value);
  RegistryMetaRow copyWithCompanion(RegistryMetaCompanion data) {
    return RegistryMetaRow(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('RegistryMetaRow(')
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
      (other is RegistryMetaRow &&
          other.key == this.key &&
          other.value == this.value);
}

class RegistryMetaCompanion extends UpdateCompanion<RegistryMetaRow> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const RegistryMetaCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  RegistryMetaCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<RegistryMetaRow> custom({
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

  RegistryMetaCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return RegistryMetaCompanion(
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
    return (StringBuffer('RegistryMetaCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AgentsTable extends Agents with TableInfo<$AgentsTable, AgentRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AgentsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _workspaceIdMeta = const VerificationMeta(
    'workspaceId',
  );
  @override
  late final GeneratedColumn<String> workspaceId = GeneratedColumn<String>(
    'workspace_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _parentIdMeta = const VerificationMeta(
    'parentId',
  );
  @override
  late final GeneratedColumn<String> parentId = GeneratedColumn<String>(
    'parent_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    additionalChecks: GeneratedColumn.checkTextLength(
      minTextLength: 1,
      maxTextLength: 120,
    ),
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _iconKeyMeta = const VerificationMeta(
    'iconKey',
  );
  @override
  late final GeneratedColumn<String> iconKey = GeneratedColumn<String>(
    'icon_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _agentTypeMeta = const VerificationMeta(
    'agentType',
  );
  @override
  late final GeneratedColumn<String> agentType = GeneratedColumn<String>(
    'agent_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _posXMeta = const VerificationMeta('posX');
  @override
  late final GeneratedColumn<double> posX = GeneratedColumn<double>(
    'pos_x',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _posYMeta = const VerificationMeta('posY');
  @override
  late final GeneratedColumn<double> posY = GeneratedColumn<double>(
    'pos_y',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isSampleMeta = const VerificationMeta(
    'isSample',
  );
  @override
  late final GeneratedColumn<bool> isSample = GeneratedColumn<bool>(
    'is_sample',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_sample" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    workspaceId,
    parentId,
    name,
    description,
    iconKey,
    agentType,
    status,
    posX,
    posY,
    isSample,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'agents';
  @override
  VerificationContext validateIntegrity(
    Insertable<AgentRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('workspace_id')) {
      context.handle(
        _workspaceIdMeta,
        workspaceId.isAcceptableOrUnknown(
          data['workspace_id']!,
          _workspaceIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_workspaceIdMeta);
    }
    if (data.containsKey('parent_id')) {
      context.handle(
        _parentIdMeta,
        parentId.isAcceptableOrUnknown(data['parent_id']!, _parentIdMeta),
      );
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    if (data.containsKey('icon_key')) {
      context.handle(
        _iconKeyMeta,
        iconKey.isAcceptableOrUnknown(data['icon_key']!, _iconKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_iconKeyMeta);
    }
    if (data.containsKey('agent_type')) {
      context.handle(
        _agentTypeMeta,
        agentType.isAcceptableOrUnknown(data['agent_type']!, _agentTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_agentTypeMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('pos_x')) {
      context.handle(
        _posXMeta,
        posX.isAcceptableOrUnknown(data['pos_x']!, _posXMeta),
      );
    }
    if (data.containsKey('pos_y')) {
      context.handle(
        _posYMeta,
        posY.isAcceptableOrUnknown(data['pos_y']!, _posYMeta),
      );
    }
    if (data.containsKey('is_sample')) {
      context.handle(
        _isSampleMeta,
        isSample.isAcceptableOrUnknown(data['is_sample']!, _isSampleMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AgentRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AgentRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      workspaceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}workspace_id'],
      )!,
      parentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}parent_id'],
      ),
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      ),
      iconKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon_key'],
      )!,
      agentType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}agent_type'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      posX: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}pos_x'],
      ),
      posY: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}pos_y'],
      ),
      isSample: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_sample'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $AgentsTable createAlias(String alias) {
    return $AgentsTable(attachedDatabase, alias);
  }
}

class AgentRow extends DataClass implements Insertable<AgentRow> {
  final String id;
  final String workspaceId;
  final String? parentId;
  final String name;
  final String? description;
  final String iconKey;
  final String agentType;
  final String status;
  final double? posX;
  final double? posY;
  final bool isSample;
  final int createdAt;
  final int updatedAt;
  const AgentRow({
    required this.id,
    required this.workspaceId,
    this.parentId,
    required this.name,
    this.description,
    required this.iconKey,
    required this.agentType,
    required this.status,
    this.posX,
    this.posY,
    required this.isSample,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['workspace_id'] = Variable<String>(workspaceId);
    if (!nullToAbsent || parentId != null) {
      map['parent_id'] = Variable<String>(parentId);
    }
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || description != null) {
      map['description'] = Variable<String>(description);
    }
    map['icon_key'] = Variable<String>(iconKey);
    map['agent_type'] = Variable<String>(agentType);
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || posX != null) {
      map['pos_x'] = Variable<double>(posX);
    }
    if (!nullToAbsent || posY != null) {
      map['pos_y'] = Variable<double>(posY);
    }
    map['is_sample'] = Variable<bool>(isSample);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  AgentsCompanion toCompanion(bool nullToAbsent) {
    return AgentsCompanion(
      id: Value(id),
      workspaceId: Value(workspaceId),
      parentId: parentId == null && nullToAbsent
          ? const Value.absent()
          : Value(parentId),
      name: Value(name),
      description: description == null && nullToAbsent
          ? const Value.absent()
          : Value(description),
      iconKey: Value(iconKey),
      agentType: Value(agentType),
      status: Value(status),
      posX: posX == null && nullToAbsent ? const Value.absent() : Value(posX),
      posY: posY == null && nullToAbsent ? const Value.absent() : Value(posY),
      isSample: Value(isSample),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory AgentRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AgentRow(
      id: serializer.fromJson<String>(json['id']),
      workspaceId: serializer.fromJson<String>(json['workspaceId']),
      parentId: serializer.fromJson<String?>(json['parentId']),
      name: serializer.fromJson<String>(json['name']),
      description: serializer.fromJson<String?>(json['description']),
      iconKey: serializer.fromJson<String>(json['iconKey']),
      agentType: serializer.fromJson<String>(json['agentType']),
      status: serializer.fromJson<String>(json['status']),
      posX: serializer.fromJson<double?>(json['posX']),
      posY: serializer.fromJson<double?>(json['posY']),
      isSample: serializer.fromJson<bool>(json['isSample']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'workspaceId': serializer.toJson<String>(workspaceId),
      'parentId': serializer.toJson<String?>(parentId),
      'name': serializer.toJson<String>(name),
      'description': serializer.toJson<String?>(description),
      'iconKey': serializer.toJson<String>(iconKey),
      'agentType': serializer.toJson<String>(agentType),
      'status': serializer.toJson<String>(status),
      'posX': serializer.toJson<double?>(posX),
      'posY': serializer.toJson<double?>(posY),
      'isSample': serializer.toJson<bool>(isSample),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  AgentRow copyWith({
    String? id,
    String? workspaceId,
    Value<String?> parentId = const Value.absent(),
    String? name,
    Value<String?> description = const Value.absent(),
    String? iconKey,
    String? agentType,
    String? status,
    Value<double?> posX = const Value.absent(),
    Value<double?> posY = const Value.absent(),
    bool? isSample,
    int? createdAt,
    int? updatedAt,
  }) => AgentRow(
    id: id ?? this.id,
    workspaceId: workspaceId ?? this.workspaceId,
    parentId: parentId.present ? parentId.value : this.parentId,
    name: name ?? this.name,
    description: description.present ? description.value : this.description,
    iconKey: iconKey ?? this.iconKey,
    agentType: agentType ?? this.agentType,
    status: status ?? this.status,
    posX: posX.present ? posX.value : this.posX,
    posY: posY.present ? posY.value : this.posY,
    isSample: isSample ?? this.isSample,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  AgentRow copyWithCompanion(AgentsCompanion data) {
    return AgentRow(
      id: data.id.present ? data.id.value : this.id,
      workspaceId: data.workspaceId.present
          ? data.workspaceId.value
          : this.workspaceId,
      parentId: data.parentId.present ? data.parentId.value : this.parentId,
      name: data.name.present ? data.name.value : this.name,
      description: data.description.present
          ? data.description.value
          : this.description,
      iconKey: data.iconKey.present ? data.iconKey.value : this.iconKey,
      agentType: data.agentType.present ? data.agentType.value : this.agentType,
      status: data.status.present ? data.status.value : this.status,
      posX: data.posX.present ? data.posX.value : this.posX,
      posY: data.posY.present ? data.posY.value : this.posY,
      isSample: data.isSample.present ? data.isSample.value : this.isSample,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AgentRow(')
          ..write('id: $id, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('parentId: $parentId, ')
          ..write('name: $name, ')
          ..write('description: $description, ')
          ..write('iconKey: $iconKey, ')
          ..write('agentType: $agentType, ')
          ..write('status: $status, ')
          ..write('posX: $posX, ')
          ..write('posY: $posY, ')
          ..write('isSample: $isSample, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    workspaceId,
    parentId,
    name,
    description,
    iconKey,
    agentType,
    status,
    posX,
    posY,
    isSample,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentRow &&
          other.id == this.id &&
          other.workspaceId == this.workspaceId &&
          other.parentId == this.parentId &&
          other.name == this.name &&
          other.description == this.description &&
          other.iconKey == this.iconKey &&
          other.agentType == this.agentType &&
          other.status == this.status &&
          other.posX == this.posX &&
          other.posY == this.posY &&
          other.isSample == this.isSample &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class AgentsCompanion extends UpdateCompanion<AgentRow> {
  final Value<String> id;
  final Value<String> workspaceId;
  final Value<String?> parentId;
  final Value<String> name;
  final Value<String?> description;
  final Value<String> iconKey;
  final Value<String> agentType;
  final Value<String> status;
  final Value<double?> posX;
  final Value<double?> posY;
  final Value<bool> isSample;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const AgentsCompanion({
    this.id = const Value.absent(),
    this.workspaceId = const Value.absent(),
    this.parentId = const Value.absent(),
    this.name = const Value.absent(),
    this.description = const Value.absent(),
    this.iconKey = const Value.absent(),
    this.agentType = const Value.absent(),
    this.status = const Value.absent(),
    this.posX = const Value.absent(),
    this.posY = const Value.absent(),
    this.isSample = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentsCompanion.insert({
    required String id,
    required String workspaceId,
    this.parentId = const Value.absent(),
    required String name,
    this.description = const Value.absent(),
    required String iconKey,
    required String agentType,
    required String status,
    this.posX = const Value.absent(),
    this.posY = const Value.absent(),
    this.isSample = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       workspaceId = Value(workspaceId),
       name = Value(name),
       iconKey = Value(iconKey),
       agentType = Value(agentType),
       status = Value(status),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<AgentRow> custom({
    Expression<String>? id,
    Expression<String>? workspaceId,
    Expression<String>? parentId,
    Expression<String>? name,
    Expression<String>? description,
    Expression<String>? iconKey,
    Expression<String>? agentType,
    Expression<String>? status,
    Expression<double>? posX,
    Expression<double>? posY,
    Expression<bool>? isSample,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (workspaceId != null) 'workspace_id': workspaceId,
      if (parentId != null) 'parent_id': parentId,
      if (name != null) 'name': name,
      if (description != null) 'description': description,
      if (iconKey != null) 'icon_key': iconKey,
      if (agentType != null) 'agent_type': agentType,
      if (status != null) 'status': status,
      if (posX != null) 'pos_x': posX,
      if (posY != null) 'pos_y': posY,
      if (isSample != null) 'is_sample': isSample,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AgentsCompanion copyWith({
    Value<String>? id,
    Value<String>? workspaceId,
    Value<String?>? parentId,
    Value<String>? name,
    Value<String?>? description,
    Value<String>? iconKey,
    Value<String>? agentType,
    Value<String>? status,
    Value<double?>? posX,
    Value<double?>? posY,
    Value<bool>? isSample,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return AgentsCompanion(
      id: id ?? this.id,
      workspaceId: workspaceId ?? this.workspaceId,
      parentId: parentId ?? this.parentId,
      name: name ?? this.name,
      description: description ?? this.description,
      iconKey: iconKey ?? this.iconKey,
      agentType: agentType ?? this.agentType,
      status: status ?? this.status,
      posX: posX ?? this.posX,
      posY: posY ?? this.posY,
      isSample: isSample ?? this.isSample,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (workspaceId.present) {
      map['workspace_id'] = Variable<String>(workspaceId.value);
    }
    if (parentId.present) {
      map['parent_id'] = Variable<String>(parentId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (iconKey.present) {
      map['icon_key'] = Variable<String>(iconKey.value);
    }
    if (agentType.present) {
      map['agent_type'] = Variable<String>(agentType.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (posX.present) {
      map['pos_x'] = Variable<double>(posX.value);
    }
    if (posY.present) {
      map['pos_y'] = Variable<double>(posY.value);
    }
    if (isSample.present) {
      map['is_sample'] = Variable<bool>(isSample.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AgentsCompanion(')
          ..write('id: $id, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('parentId: $parentId, ')
          ..write('name: $name, ')
          ..write('description: $description, ')
          ..write('iconKey: $iconKey, ')
          ..write('agentType: $agentType, ')
          ..write('status: $status, ')
          ..write('posX: $posX, ')
          ..write('posY: $posY, ')
          ..write('isSample: $isSample, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AgentRelationshipsTable extends AgentRelationships
    with TableInfo<$AgentRelationshipsTable, AgentRelationshipRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AgentRelationshipsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _workspaceIdMeta = const VerificationMeta(
    'workspaceId',
  );
  @override
  late final GeneratedColumn<String> workspaceId = GeneratedColumn<String>(
    'workspace_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceAgentIdMeta = const VerificationMeta(
    'sourceAgentId',
  );
  @override
  late final GeneratedColumn<String> sourceAgentId = GeneratedColumn<String>(
    'source_agent_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _targetAgentIdMeta = const VerificationMeta(
    'targetAgentId',
  );
  @override
  late final GeneratedColumn<String> targetAgentId = GeneratedColumn<String>(
    'target_agent_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _relTypeMeta = const VerificationMeta(
    'relType',
  );
  @override
  late final GeneratedColumn<String> relType = GeneratedColumn<String>(
    'rel_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _labelMeta = const VerificationMeta('label');
  @override
  late final GeneratedColumn<String> label = GeneratedColumn<String>(
    'label',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _isSampleMeta = const VerificationMeta(
    'isSample',
  );
  @override
  late final GeneratedColumn<bool> isSample = GeneratedColumn<bool>(
    'is_sample',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_sample" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    workspaceId,
    sourceAgentId,
    targetAgentId,
    relType,
    label,
    isSample,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'agent_relationships';
  @override
  VerificationContext validateIntegrity(
    Insertable<AgentRelationshipRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('workspace_id')) {
      context.handle(
        _workspaceIdMeta,
        workspaceId.isAcceptableOrUnknown(
          data['workspace_id']!,
          _workspaceIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_workspaceIdMeta);
    }
    if (data.containsKey('source_agent_id')) {
      context.handle(
        _sourceAgentIdMeta,
        sourceAgentId.isAcceptableOrUnknown(
          data['source_agent_id']!,
          _sourceAgentIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_sourceAgentIdMeta);
    }
    if (data.containsKey('target_agent_id')) {
      context.handle(
        _targetAgentIdMeta,
        targetAgentId.isAcceptableOrUnknown(
          data['target_agent_id']!,
          _targetAgentIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_targetAgentIdMeta);
    }
    if (data.containsKey('rel_type')) {
      context.handle(
        _relTypeMeta,
        relType.isAcceptableOrUnknown(data['rel_type']!, _relTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_relTypeMeta);
    }
    if (data.containsKey('label')) {
      context.handle(
        _labelMeta,
        label.isAcceptableOrUnknown(data['label']!, _labelMeta),
      );
    }
    if (data.containsKey('is_sample')) {
      context.handle(
        _isSampleMeta,
        isSample.isAcceptableOrUnknown(data['is_sample']!, _isSampleMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AgentRelationshipRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AgentRelationshipRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      workspaceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}workspace_id'],
      )!,
      sourceAgentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_agent_id'],
      )!,
      targetAgentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}target_agent_id'],
      )!,
      relType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}rel_type'],
      )!,
      label: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}label'],
      ),
      isSample: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_sample'],
      )!,
    );
  }

  @override
  $AgentRelationshipsTable createAlias(String alias) {
    return $AgentRelationshipsTable(attachedDatabase, alias);
  }
}

class AgentRelationshipRow extends DataClass
    implements Insertable<AgentRelationshipRow> {
  final String id;
  final String workspaceId;
  final String sourceAgentId;
  final String targetAgentId;
  final String relType;
  final String? label;
  final bool isSample;
  const AgentRelationshipRow({
    required this.id,
    required this.workspaceId,
    required this.sourceAgentId,
    required this.targetAgentId,
    required this.relType,
    this.label,
    required this.isSample,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['workspace_id'] = Variable<String>(workspaceId);
    map['source_agent_id'] = Variable<String>(sourceAgentId);
    map['target_agent_id'] = Variable<String>(targetAgentId);
    map['rel_type'] = Variable<String>(relType);
    if (!nullToAbsent || label != null) {
      map['label'] = Variable<String>(label);
    }
    map['is_sample'] = Variable<bool>(isSample);
    return map;
  }

  AgentRelationshipsCompanion toCompanion(bool nullToAbsent) {
    return AgentRelationshipsCompanion(
      id: Value(id),
      workspaceId: Value(workspaceId),
      sourceAgentId: Value(sourceAgentId),
      targetAgentId: Value(targetAgentId),
      relType: Value(relType),
      label: label == null && nullToAbsent
          ? const Value.absent()
          : Value(label),
      isSample: Value(isSample),
    );
  }

  factory AgentRelationshipRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AgentRelationshipRow(
      id: serializer.fromJson<String>(json['id']),
      workspaceId: serializer.fromJson<String>(json['workspaceId']),
      sourceAgentId: serializer.fromJson<String>(json['sourceAgentId']),
      targetAgentId: serializer.fromJson<String>(json['targetAgentId']),
      relType: serializer.fromJson<String>(json['relType']),
      label: serializer.fromJson<String?>(json['label']),
      isSample: serializer.fromJson<bool>(json['isSample']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'workspaceId': serializer.toJson<String>(workspaceId),
      'sourceAgentId': serializer.toJson<String>(sourceAgentId),
      'targetAgentId': serializer.toJson<String>(targetAgentId),
      'relType': serializer.toJson<String>(relType),
      'label': serializer.toJson<String?>(label),
      'isSample': serializer.toJson<bool>(isSample),
    };
  }

  AgentRelationshipRow copyWith({
    String? id,
    String? workspaceId,
    String? sourceAgentId,
    String? targetAgentId,
    String? relType,
    Value<String?> label = const Value.absent(),
    bool? isSample,
  }) => AgentRelationshipRow(
    id: id ?? this.id,
    workspaceId: workspaceId ?? this.workspaceId,
    sourceAgentId: sourceAgentId ?? this.sourceAgentId,
    targetAgentId: targetAgentId ?? this.targetAgentId,
    relType: relType ?? this.relType,
    label: label.present ? label.value : this.label,
    isSample: isSample ?? this.isSample,
  );
  AgentRelationshipRow copyWithCompanion(AgentRelationshipsCompanion data) {
    return AgentRelationshipRow(
      id: data.id.present ? data.id.value : this.id,
      workspaceId: data.workspaceId.present
          ? data.workspaceId.value
          : this.workspaceId,
      sourceAgentId: data.sourceAgentId.present
          ? data.sourceAgentId.value
          : this.sourceAgentId,
      targetAgentId: data.targetAgentId.present
          ? data.targetAgentId.value
          : this.targetAgentId,
      relType: data.relType.present ? data.relType.value : this.relType,
      label: data.label.present ? data.label.value : this.label,
      isSample: data.isSample.present ? data.isSample.value : this.isSample,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AgentRelationshipRow(')
          ..write('id: $id, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('sourceAgentId: $sourceAgentId, ')
          ..write('targetAgentId: $targetAgentId, ')
          ..write('relType: $relType, ')
          ..write('label: $label, ')
          ..write('isSample: $isSample')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    workspaceId,
    sourceAgentId,
    targetAgentId,
    relType,
    label,
    isSample,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentRelationshipRow &&
          other.id == this.id &&
          other.workspaceId == this.workspaceId &&
          other.sourceAgentId == this.sourceAgentId &&
          other.targetAgentId == this.targetAgentId &&
          other.relType == this.relType &&
          other.label == this.label &&
          other.isSample == this.isSample);
}

class AgentRelationshipsCompanion
    extends UpdateCompanion<AgentRelationshipRow> {
  final Value<String> id;
  final Value<String> workspaceId;
  final Value<String> sourceAgentId;
  final Value<String> targetAgentId;
  final Value<String> relType;
  final Value<String?> label;
  final Value<bool> isSample;
  final Value<int> rowid;
  const AgentRelationshipsCompanion({
    this.id = const Value.absent(),
    this.workspaceId = const Value.absent(),
    this.sourceAgentId = const Value.absent(),
    this.targetAgentId = const Value.absent(),
    this.relType = const Value.absent(),
    this.label = const Value.absent(),
    this.isSample = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentRelationshipsCompanion.insert({
    required String id,
    required String workspaceId,
    required String sourceAgentId,
    required String targetAgentId,
    required String relType,
    this.label = const Value.absent(),
    this.isSample = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       workspaceId = Value(workspaceId),
       sourceAgentId = Value(sourceAgentId),
       targetAgentId = Value(targetAgentId),
       relType = Value(relType);
  static Insertable<AgentRelationshipRow> custom({
    Expression<String>? id,
    Expression<String>? workspaceId,
    Expression<String>? sourceAgentId,
    Expression<String>? targetAgentId,
    Expression<String>? relType,
    Expression<String>? label,
    Expression<bool>? isSample,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (workspaceId != null) 'workspace_id': workspaceId,
      if (sourceAgentId != null) 'source_agent_id': sourceAgentId,
      if (targetAgentId != null) 'target_agent_id': targetAgentId,
      if (relType != null) 'rel_type': relType,
      if (label != null) 'label': label,
      if (isSample != null) 'is_sample': isSample,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AgentRelationshipsCompanion copyWith({
    Value<String>? id,
    Value<String>? workspaceId,
    Value<String>? sourceAgentId,
    Value<String>? targetAgentId,
    Value<String>? relType,
    Value<String?>? label,
    Value<bool>? isSample,
    Value<int>? rowid,
  }) {
    return AgentRelationshipsCompanion(
      id: id ?? this.id,
      workspaceId: workspaceId ?? this.workspaceId,
      sourceAgentId: sourceAgentId ?? this.sourceAgentId,
      targetAgentId: targetAgentId ?? this.targetAgentId,
      relType: relType ?? this.relType,
      label: label ?? this.label,
      isSample: isSample ?? this.isSample,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (workspaceId.present) {
      map['workspace_id'] = Variable<String>(workspaceId.value);
    }
    if (sourceAgentId.present) {
      map['source_agent_id'] = Variable<String>(sourceAgentId.value);
    }
    if (targetAgentId.present) {
      map['target_agent_id'] = Variable<String>(targetAgentId.value);
    }
    if (relType.present) {
      map['rel_type'] = Variable<String>(relType.value);
    }
    if (label.present) {
      map['label'] = Variable<String>(label.value);
    }
    if (isSample.present) {
      map['is_sample'] = Variable<bool>(isSample.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AgentRelationshipsCompanion(')
          ..write('id: $id, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('sourceAgentId: $sourceAgentId, ')
          ..write('targetAgentId: $targetAgentId, ')
          ..write('relType: $relType, ')
          ..write('label: $label, ')
          ..write('isSample: $isSample, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AgentSoulsTable extends AgentSouls
    with TableInfo<$AgentSoulsTable, AgentSoulRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AgentSoulsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _agentIdMeta = const VerificationMeta(
    'agentId',
  );
  @override
  late final GeneratedColumn<String> agentId = GeneratedColumn<String>(
    'agent_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _purposeMeta = const VerificationMeta(
    'purpose',
  );
  @override
  late final GeneratedColumn<String> purpose = GeneratedColumn<String>(
    'purpose',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _personalityMeta = const VerificationMeta(
    'personality',
  );
  @override
  late final GeneratedColumn<String> personality = GeneratedColumn<String>(
    'personality',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _systemInstructionsMeta =
      const VerificationMeta('systemInstructions');
  @override
  late final GeneratedColumn<String> systemInstructions =
      GeneratedColumn<String>(
        'system_instructions',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant(''),
      );
  static const VerificationMeta _behavioralPrinciplesMeta =
      const VerificationMeta('behavioralPrinciples');
  @override
  late final GeneratedColumn<String> behavioralPrinciples =
      GeneratedColumn<String>(
        'behavioral_principles',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant(''),
      );
  static const VerificationMeta _constraintsMeta = const VerificationMeta(
    'constraints',
  );
  @override
  late final GeneratedColumn<String> constraints = GeneratedColumn<String>(
    'constraints',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _identityNotesMeta = const VerificationMeta(
    'identityNotes',
  );
  @override
  late final GeneratedColumn<String> identityNotes = GeneratedColumn<String>(
    'identity_notes',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  List<GeneratedColumn> get $columns => [
    agentId,
    purpose,
    personality,
    systemInstructions,
    behavioralPrinciples,
    constraints,
    identityNotes,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'agent_souls';
  @override
  VerificationContext validateIntegrity(
    Insertable<AgentSoulRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('agent_id')) {
      context.handle(
        _agentIdMeta,
        agentId.isAcceptableOrUnknown(data['agent_id']!, _agentIdMeta),
      );
    } else if (isInserting) {
      context.missing(_agentIdMeta);
    }
    if (data.containsKey('purpose')) {
      context.handle(
        _purposeMeta,
        purpose.isAcceptableOrUnknown(data['purpose']!, _purposeMeta),
      );
    }
    if (data.containsKey('personality')) {
      context.handle(
        _personalityMeta,
        personality.isAcceptableOrUnknown(
          data['personality']!,
          _personalityMeta,
        ),
      );
    }
    if (data.containsKey('system_instructions')) {
      context.handle(
        _systemInstructionsMeta,
        systemInstructions.isAcceptableOrUnknown(
          data['system_instructions']!,
          _systemInstructionsMeta,
        ),
      );
    }
    if (data.containsKey('behavioral_principles')) {
      context.handle(
        _behavioralPrinciplesMeta,
        behavioralPrinciples.isAcceptableOrUnknown(
          data['behavioral_principles']!,
          _behavioralPrinciplesMeta,
        ),
      );
    }
    if (data.containsKey('constraints')) {
      context.handle(
        _constraintsMeta,
        constraints.isAcceptableOrUnknown(
          data['constraints']!,
          _constraintsMeta,
        ),
      );
    }
    if (data.containsKey('identity_notes')) {
      context.handle(
        _identityNotesMeta,
        identityNotes.isAcceptableOrUnknown(
          data['identity_notes']!,
          _identityNotesMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {agentId};
  @override
  AgentSoulRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AgentSoulRow(
      agentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}agent_id'],
      )!,
      purpose: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}purpose'],
      )!,
      personality: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}personality'],
      )!,
      systemInstructions: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}system_instructions'],
      )!,
      behavioralPrinciples: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}behavioral_principles'],
      )!,
      constraints: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}constraints'],
      )!,
      identityNotes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}identity_notes'],
      )!,
    );
  }

  @override
  $AgentSoulsTable createAlias(String alias) {
    return $AgentSoulsTable(attachedDatabase, alias);
  }
}

class AgentSoulRow extends DataClass implements Insertable<AgentSoulRow> {
  final String agentId;
  final String purpose;
  final String personality;
  final String systemInstructions;
  final String behavioralPrinciples;
  final String constraints;
  final String identityNotes;
  const AgentSoulRow({
    required this.agentId,
    required this.purpose,
    required this.personality,
    required this.systemInstructions,
    required this.behavioralPrinciples,
    required this.constraints,
    required this.identityNotes,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['agent_id'] = Variable<String>(agentId);
    map['purpose'] = Variable<String>(purpose);
    map['personality'] = Variable<String>(personality);
    map['system_instructions'] = Variable<String>(systemInstructions);
    map['behavioral_principles'] = Variable<String>(behavioralPrinciples);
    map['constraints'] = Variable<String>(constraints);
    map['identity_notes'] = Variable<String>(identityNotes);
    return map;
  }

  AgentSoulsCompanion toCompanion(bool nullToAbsent) {
    return AgentSoulsCompanion(
      agentId: Value(agentId),
      purpose: Value(purpose),
      personality: Value(personality),
      systemInstructions: Value(systemInstructions),
      behavioralPrinciples: Value(behavioralPrinciples),
      constraints: Value(constraints),
      identityNotes: Value(identityNotes),
    );
  }

  factory AgentSoulRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AgentSoulRow(
      agentId: serializer.fromJson<String>(json['agentId']),
      purpose: serializer.fromJson<String>(json['purpose']),
      personality: serializer.fromJson<String>(json['personality']),
      systemInstructions: serializer.fromJson<String>(
        json['systemInstructions'],
      ),
      behavioralPrinciples: serializer.fromJson<String>(
        json['behavioralPrinciples'],
      ),
      constraints: serializer.fromJson<String>(json['constraints']),
      identityNotes: serializer.fromJson<String>(json['identityNotes']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'agentId': serializer.toJson<String>(agentId),
      'purpose': serializer.toJson<String>(purpose),
      'personality': serializer.toJson<String>(personality),
      'systemInstructions': serializer.toJson<String>(systemInstructions),
      'behavioralPrinciples': serializer.toJson<String>(behavioralPrinciples),
      'constraints': serializer.toJson<String>(constraints),
      'identityNotes': serializer.toJson<String>(identityNotes),
    };
  }

  AgentSoulRow copyWith({
    String? agentId,
    String? purpose,
    String? personality,
    String? systemInstructions,
    String? behavioralPrinciples,
    String? constraints,
    String? identityNotes,
  }) => AgentSoulRow(
    agentId: agentId ?? this.agentId,
    purpose: purpose ?? this.purpose,
    personality: personality ?? this.personality,
    systemInstructions: systemInstructions ?? this.systemInstructions,
    behavioralPrinciples: behavioralPrinciples ?? this.behavioralPrinciples,
    constraints: constraints ?? this.constraints,
    identityNotes: identityNotes ?? this.identityNotes,
  );
  AgentSoulRow copyWithCompanion(AgentSoulsCompanion data) {
    return AgentSoulRow(
      agentId: data.agentId.present ? data.agentId.value : this.agentId,
      purpose: data.purpose.present ? data.purpose.value : this.purpose,
      personality: data.personality.present
          ? data.personality.value
          : this.personality,
      systemInstructions: data.systemInstructions.present
          ? data.systemInstructions.value
          : this.systemInstructions,
      behavioralPrinciples: data.behavioralPrinciples.present
          ? data.behavioralPrinciples.value
          : this.behavioralPrinciples,
      constraints: data.constraints.present
          ? data.constraints.value
          : this.constraints,
      identityNotes: data.identityNotes.present
          ? data.identityNotes.value
          : this.identityNotes,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AgentSoulRow(')
          ..write('agentId: $agentId, ')
          ..write('purpose: $purpose, ')
          ..write('personality: $personality, ')
          ..write('systemInstructions: $systemInstructions, ')
          ..write('behavioralPrinciples: $behavioralPrinciples, ')
          ..write('constraints: $constraints, ')
          ..write('identityNotes: $identityNotes')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    agentId,
    purpose,
    personality,
    systemInstructions,
    behavioralPrinciples,
    constraints,
    identityNotes,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentSoulRow &&
          other.agentId == this.agentId &&
          other.purpose == this.purpose &&
          other.personality == this.personality &&
          other.systemInstructions == this.systemInstructions &&
          other.behavioralPrinciples == this.behavioralPrinciples &&
          other.constraints == this.constraints &&
          other.identityNotes == this.identityNotes);
}

class AgentSoulsCompanion extends UpdateCompanion<AgentSoulRow> {
  final Value<String> agentId;
  final Value<String> purpose;
  final Value<String> personality;
  final Value<String> systemInstructions;
  final Value<String> behavioralPrinciples;
  final Value<String> constraints;
  final Value<String> identityNotes;
  final Value<int> rowid;
  const AgentSoulsCompanion({
    this.agentId = const Value.absent(),
    this.purpose = const Value.absent(),
    this.personality = const Value.absent(),
    this.systemInstructions = const Value.absent(),
    this.behavioralPrinciples = const Value.absent(),
    this.constraints = const Value.absent(),
    this.identityNotes = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentSoulsCompanion.insert({
    required String agentId,
    this.purpose = const Value.absent(),
    this.personality = const Value.absent(),
    this.systemInstructions = const Value.absent(),
    this.behavioralPrinciples = const Value.absent(),
    this.constraints = const Value.absent(),
    this.identityNotes = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : agentId = Value(agentId);
  static Insertable<AgentSoulRow> custom({
    Expression<String>? agentId,
    Expression<String>? purpose,
    Expression<String>? personality,
    Expression<String>? systemInstructions,
    Expression<String>? behavioralPrinciples,
    Expression<String>? constraints,
    Expression<String>? identityNotes,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (agentId != null) 'agent_id': agentId,
      if (purpose != null) 'purpose': purpose,
      if (personality != null) 'personality': personality,
      if (systemInstructions != null) 'system_instructions': systemInstructions,
      if (behavioralPrinciples != null)
        'behavioral_principles': behavioralPrinciples,
      if (constraints != null) 'constraints': constraints,
      if (identityNotes != null) 'identity_notes': identityNotes,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AgentSoulsCompanion copyWith({
    Value<String>? agentId,
    Value<String>? purpose,
    Value<String>? personality,
    Value<String>? systemInstructions,
    Value<String>? behavioralPrinciples,
    Value<String>? constraints,
    Value<String>? identityNotes,
    Value<int>? rowid,
  }) {
    return AgentSoulsCompanion(
      agentId: agentId ?? this.agentId,
      purpose: purpose ?? this.purpose,
      personality: personality ?? this.personality,
      systemInstructions: systemInstructions ?? this.systemInstructions,
      behavioralPrinciples: behavioralPrinciples ?? this.behavioralPrinciples,
      constraints: constraints ?? this.constraints,
      identityNotes: identityNotes ?? this.identityNotes,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (agentId.present) {
      map['agent_id'] = Variable<String>(agentId.value);
    }
    if (purpose.present) {
      map['purpose'] = Variable<String>(purpose.value);
    }
    if (personality.present) {
      map['personality'] = Variable<String>(personality.value);
    }
    if (systemInstructions.present) {
      map['system_instructions'] = Variable<String>(systemInstructions.value);
    }
    if (behavioralPrinciples.present) {
      map['behavioral_principles'] = Variable<String>(
        behavioralPrinciples.value,
      );
    }
    if (constraints.present) {
      map['constraints'] = Variable<String>(constraints.value);
    }
    if (identityNotes.present) {
      map['identity_notes'] = Variable<String>(identityNotes.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AgentSoulsCompanion(')
          ..write('agentId: $agentId, ')
          ..write('purpose: $purpose, ')
          ..write('personality: $personality, ')
          ..write('systemInstructions: $systemInstructions, ')
          ..write('behavioralPrinciples: $behavioralPrinciples, ')
          ..write('constraints: $constraints, ')
          ..write('identityNotes: $identityNotes, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AgentBrainsTable extends AgentBrains
    with TableInfo<$AgentBrainsTable, AgentBrainRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AgentBrainsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _agentIdMeta = const VerificationMeta(
    'agentId',
  );
  @override
  late final GeneratedColumn<String> agentId = GeneratedColumn<String>(
    'agent_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _providerMeta = const VerificationMeta(
    'provider',
  );
  @override
  late final GeneratedColumn<String> provider = GeneratedColumn<String>(
    'provider',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('OpenAI'),
  );
  static const VerificationMeta _modelNameMeta = const VerificationMeta(
    'modelName',
  );
  @override
  late final GeneratedColumn<String> modelName = GeneratedColumn<String>(
    'model_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('gpt-4.1'),
  );
  static const VerificationMeta _fallbackModelMeta = const VerificationMeta(
    'fallbackModel',
  );
  @override
  late final GeneratedColumn<String> fallbackModel = GeneratedColumn<String>(
    'fallback_model',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _primaryModelIdMeta = const VerificationMeta(
    'primaryModelId',
  );
  @override
  late final GeneratedColumn<String> primaryModelId = GeneratedColumn<String>(
    'primary_model_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _fallbackModelIdMeta = const VerificationMeta(
    'fallbackModelId',
  );
  @override
  late final GeneratedColumn<String> fallbackModelId = GeneratedColumn<String>(
    'fallback_model_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _reasoningModeMeta = const VerificationMeta(
    'reasoningMode',
  );
  @override
  late final GeneratedColumn<String> reasoningMode = GeneratedColumn<String>(
    'reasoning_mode',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('Balanced'),
  );
  static const VerificationMeta _planningBehaviorMeta = const VerificationMeta(
    'planningBehavior',
  );
  @override
  late final GeneratedColumn<String> planningBehavior = GeneratedColumn<String>(
    'planning_behavior',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('Direct'),
  );
  static const VerificationMeta _taskDecompositionMeta = const VerificationMeta(
    'taskDecomposition',
  );
  @override
  late final GeneratedColumn<String> taskDecomposition =
      GeneratedColumn<String>(
        'task_decomposition',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('Single-step'),
      );
  static const VerificationMeta _contextManagementMeta = const VerificationMeta(
    'contextManagement',
  );
  @override
  late final GeneratedColumn<String> contextManagement =
      GeneratedColumn<String>(
        'context_management',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('Sliding window'),
      );
  static const VerificationMeta _decisionStrategyMeta = const VerificationMeta(
    'decisionStrategy',
  );
  @override
  late final GeneratedColumn<String> decisionStrategy = GeneratedColumn<String>(
    'decision_strategy',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('Deterministic'),
  );
  static const VerificationMeta _responseStyleMeta = const VerificationMeta(
    'responseStyle',
  );
  @override
  late final GeneratedColumn<String> responseStyle = GeneratedColumn<String>(
    'response_style',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('Concise'),
  );
  static const VerificationMeta _errorHandlingMeta = const VerificationMeta(
    'errorHandling',
  );
  @override
  late final GeneratedColumn<String> errorHandling = GeneratedColumn<String>(
    'error_handling',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('Surface error'),
  );
  static const VerificationMeta _delegationStrategyMeta =
      const VerificationMeta('delegationStrategy');
  @override
  late final GeneratedColumn<String> delegationStrategy =
      GeneratedColumn<String>(
        'delegation_strategy',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('Manual'),
      );
  static const VerificationMeta _temperatureMeta = const VerificationMeta(
    'temperature',
  );
  @override
  late final GeneratedColumn<double> temperature = GeneratedColumn<double>(
    'temperature',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.4),
  );
  static const VerificationMeta _topPMeta = const VerificationMeta('topP');
  @override
  late final GeneratedColumn<double> topP = GeneratedColumn<double>(
    'top_p',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(1.0),
  );
  static const VerificationMeta _maxTokensMeta = const VerificationMeta(
    'maxTokens',
  );
  @override
  late final GeneratedColumn<int> maxTokens = GeneratedColumn<int>(
    'max_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(4096),
  );
  static const VerificationMeta _toolCallingEnabledMeta =
      const VerificationMeta('toolCallingEnabled');
  @override
  late final GeneratedColumn<bool> toolCallingEnabled = GeneratedColumn<bool>(
    'tool_calling_enabled',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("tool_calling_enabled" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _memoryRetrievalModeMeta =
      const VerificationMeta('memoryRetrievalMode');
  @override
  late final GeneratedColumn<String> memoryRetrievalMode =
      GeneratedColumn<String>(
        'memory_retrieval_mode',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('Recent + Relevant'),
      );
  static const VerificationMeta _memoryRetentionPolicyMeta =
      const VerificationMeta('memoryRetentionPolicy');
  @override
  late final GeneratedColumn<String> memoryRetentionPolicy =
      GeneratedColumn<String>(
        'memory_retention_policy',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('Unlimited'),
      );
  static const VerificationMeta _scheduleModeMeta = const VerificationMeta(
    'scheduleMode',
  );
  @override
  late final GeneratedColumn<String> scheduleMode = GeneratedColumn<String>(
    'schedule_mode',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('Manual'),
  );
  static const VerificationMeta _scheduleExpressionMeta =
      const VerificationMeta('scheduleExpression');
  @override
  late final GeneratedColumn<String> scheduleExpression =
      GeneratedColumn<String>(
        'schedule_expression',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant(''),
      );
  static const VerificationMeta _isLocalModelMeta = const VerificationMeta(
    'isLocalModel',
  );
  @override
  late final GeneratedColumn<bool> isLocalModel = GeneratedColumn<bool>(
    'is_local_model',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_local_model" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _apiCredentialRefMeta = const VerificationMeta(
    'apiCredentialRef',
  );
  @override
  late final GeneratedColumn<String> apiCredentialRef = GeneratedColumn<String>(
    'api_credential_ref',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  List<GeneratedColumn> get $columns => [
    agentId,
    provider,
    modelName,
    fallbackModel,
    primaryModelId,
    fallbackModelId,
    reasoningMode,
    planningBehavior,
    taskDecomposition,
    contextManagement,
    decisionStrategy,
    responseStyle,
    errorHandling,
    delegationStrategy,
    temperature,
    topP,
    maxTokens,
    toolCallingEnabled,
    memoryRetrievalMode,
    memoryRetentionPolicy,
    scheduleMode,
    scheduleExpression,
    isLocalModel,
    apiCredentialRef,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'agent_brains';
  @override
  VerificationContext validateIntegrity(
    Insertable<AgentBrainRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('agent_id')) {
      context.handle(
        _agentIdMeta,
        agentId.isAcceptableOrUnknown(data['agent_id']!, _agentIdMeta),
      );
    } else if (isInserting) {
      context.missing(_agentIdMeta);
    }
    if (data.containsKey('provider')) {
      context.handle(
        _providerMeta,
        provider.isAcceptableOrUnknown(data['provider']!, _providerMeta),
      );
    }
    if (data.containsKey('model_name')) {
      context.handle(
        _modelNameMeta,
        modelName.isAcceptableOrUnknown(data['model_name']!, _modelNameMeta),
      );
    }
    if (data.containsKey('fallback_model')) {
      context.handle(
        _fallbackModelMeta,
        fallbackModel.isAcceptableOrUnknown(
          data['fallback_model']!,
          _fallbackModelMeta,
        ),
      );
    }
    if (data.containsKey('primary_model_id')) {
      context.handle(
        _primaryModelIdMeta,
        primaryModelId.isAcceptableOrUnknown(
          data['primary_model_id']!,
          _primaryModelIdMeta,
        ),
      );
    }
    if (data.containsKey('fallback_model_id')) {
      context.handle(
        _fallbackModelIdMeta,
        fallbackModelId.isAcceptableOrUnknown(
          data['fallback_model_id']!,
          _fallbackModelIdMeta,
        ),
      );
    }
    if (data.containsKey('reasoning_mode')) {
      context.handle(
        _reasoningModeMeta,
        reasoningMode.isAcceptableOrUnknown(
          data['reasoning_mode']!,
          _reasoningModeMeta,
        ),
      );
    }
    if (data.containsKey('planning_behavior')) {
      context.handle(
        _planningBehaviorMeta,
        planningBehavior.isAcceptableOrUnknown(
          data['planning_behavior']!,
          _planningBehaviorMeta,
        ),
      );
    }
    if (data.containsKey('task_decomposition')) {
      context.handle(
        _taskDecompositionMeta,
        taskDecomposition.isAcceptableOrUnknown(
          data['task_decomposition']!,
          _taskDecompositionMeta,
        ),
      );
    }
    if (data.containsKey('context_management')) {
      context.handle(
        _contextManagementMeta,
        contextManagement.isAcceptableOrUnknown(
          data['context_management']!,
          _contextManagementMeta,
        ),
      );
    }
    if (data.containsKey('decision_strategy')) {
      context.handle(
        _decisionStrategyMeta,
        decisionStrategy.isAcceptableOrUnknown(
          data['decision_strategy']!,
          _decisionStrategyMeta,
        ),
      );
    }
    if (data.containsKey('response_style')) {
      context.handle(
        _responseStyleMeta,
        responseStyle.isAcceptableOrUnknown(
          data['response_style']!,
          _responseStyleMeta,
        ),
      );
    }
    if (data.containsKey('error_handling')) {
      context.handle(
        _errorHandlingMeta,
        errorHandling.isAcceptableOrUnknown(
          data['error_handling']!,
          _errorHandlingMeta,
        ),
      );
    }
    if (data.containsKey('delegation_strategy')) {
      context.handle(
        _delegationStrategyMeta,
        delegationStrategy.isAcceptableOrUnknown(
          data['delegation_strategy']!,
          _delegationStrategyMeta,
        ),
      );
    }
    if (data.containsKey('temperature')) {
      context.handle(
        _temperatureMeta,
        temperature.isAcceptableOrUnknown(
          data['temperature']!,
          _temperatureMeta,
        ),
      );
    }
    if (data.containsKey('top_p')) {
      context.handle(
        _topPMeta,
        topP.isAcceptableOrUnknown(data['top_p']!, _topPMeta),
      );
    }
    if (data.containsKey('max_tokens')) {
      context.handle(
        _maxTokensMeta,
        maxTokens.isAcceptableOrUnknown(data['max_tokens']!, _maxTokensMeta),
      );
    }
    if (data.containsKey('tool_calling_enabled')) {
      context.handle(
        _toolCallingEnabledMeta,
        toolCallingEnabled.isAcceptableOrUnknown(
          data['tool_calling_enabled']!,
          _toolCallingEnabledMeta,
        ),
      );
    }
    if (data.containsKey('memory_retrieval_mode')) {
      context.handle(
        _memoryRetrievalModeMeta,
        memoryRetrievalMode.isAcceptableOrUnknown(
          data['memory_retrieval_mode']!,
          _memoryRetrievalModeMeta,
        ),
      );
    }
    if (data.containsKey('memory_retention_policy')) {
      context.handle(
        _memoryRetentionPolicyMeta,
        memoryRetentionPolicy.isAcceptableOrUnknown(
          data['memory_retention_policy']!,
          _memoryRetentionPolicyMeta,
        ),
      );
    }
    if (data.containsKey('schedule_mode')) {
      context.handle(
        _scheduleModeMeta,
        scheduleMode.isAcceptableOrUnknown(
          data['schedule_mode']!,
          _scheduleModeMeta,
        ),
      );
    }
    if (data.containsKey('schedule_expression')) {
      context.handle(
        _scheduleExpressionMeta,
        scheduleExpression.isAcceptableOrUnknown(
          data['schedule_expression']!,
          _scheduleExpressionMeta,
        ),
      );
    }
    if (data.containsKey('is_local_model')) {
      context.handle(
        _isLocalModelMeta,
        isLocalModel.isAcceptableOrUnknown(
          data['is_local_model']!,
          _isLocalModelMeta,
        ),
      );
    }
    if (data.containsKey('api_credential_ref')) {
      context.handle(
        _apiCredentialRefMeta,
        apiCredentialRef.isAcceptableOrUnknown(
          data['api_credential_ref']!,
          _apiCredentialRefMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {agentId};
  @override
  AgentBrainRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AgentBrainRow(
      agentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}agent_id'],
      )!,
      provider: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}provider'],
      )!,
      modelName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model_name'],
      )!,
      fallbackModel: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fallback_model'],
      )!,
      primaryModelId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}primary_model_id'],
      ),
      fallbackModelId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fallback_model_id'],
      ),
      reasoningMode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reasoning_mode'],
      )!,
      planningBehavior: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}planning_behavior'],
      )!,
      taskDecomposition: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}task_decomposition'],
      )!,
      contextManagement: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}context_management'],
      )!,
      decisionStrategy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}decision_strategy'],
      )!,
      responseStyle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}response_style'],
      )!,
      errorHandling: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}error_handling'],
      )!,
      delegationStrategy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}delegation_strategy'],
      )!,
      temperature: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}temperature'],
      )!,
      topP: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}top_p'],
      )!,
      maxTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}max_tokens'],
      )!,
      toolCallingEnabled: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}tool_calling_enabled'],
      )!,
      memoryRetrievalMode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}memory_retrieval_mode'],
      )!,
      memoryRetentionPolicy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}memory_retention_policy'],
      )!,
      scheduleMode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}schedule_mode'],
      )!,
      scheduleExpression: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}schedule_expression'],
      )!,
      isLocalModel: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_local_model'],
      )!,
      apiCredentialRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}api_credential_ref'],
      )!,
    );
  }

  @override
  $AgentBrainsTable createAlias(String alias) {
    return $AgentBrainsTable(attachedDatabase, alias);
  }
}

class AgentBrainRow extends DataClass implements Insertable<AgentBrainRow> {
  final String agentId;
  final String provider;
  final String modelName;
  final String fallbackModel;
  final String? primaryModelId;
  final String? fallbackModelId;
  final String reasoningMode;
  final String planningBehavior;
  final String taskDecomposition;
  final String contextManagement;
  final String decisionStrategy;
  final String responseStyle;
  final String errorHandling;
  final String delegationStrategy;
  final double temperature;
  final double topP;
  final int maxTokens;
  final bool toolCallingEnabled;
  final String memoryRetrievalMode;
  final String memoryRetentionPolicy;
  final String scheduleMode;
  final String scheduleExpression;
  final bool isLocalModel;
  final String apiCredentialRef;
  const AgentBrainRow({
    required this.agentId,
    required this.provider,
    required this.modelName,
    required this.fallbackModel,
    this.primaryModelId,
    this.fallbackModelId,
    required this.reasoningMode,
    required this.planningBehavior,
    required this.taskDecomposition,
    required this.contextManagement,
    required this.decisionStrategy,
    required this.responseStyle,
    required this.errorHandling,
    required this.delegationStrategy,
    required this.temperature,
    required this.topP,
    required this.maxTokens,
    required this.toolCallingEnabled,
    required this.memoryRetrievalMode,
    required this.memoryRetentionPolicy,
    required this.scheduleMode,
    required this.scheduleExpression,
    required this.isLocalModel,
    required this.apiCredentialRef,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['agent_id'] = Variable<String>(agentId);
    map['provider'] = Variable<String>(provider);
    map['model_name'] = Variable<String>(modelName);
    map['fallback_model'] = Variable<String>(fallbackModel);
    if (!nullToAbsent || primaryModelId != null) {
      map['primary_model_id'] = Variable<String>(primaryModelId);
    }
    if (!nullToAbsent || fallbackModelId != null) {
      map['fallback_model_id'] = Variable<String>(fallbackModelId);
    }
    map['reasoning_mode'] = Variable<String>(reasoningMode);
    map['planning_behavior'] = Variable<String>(planningBehavior);
    map['task_decomposition'] = Variable<String>(taskDecomposition);
    map['context_management'] = Variable<String>(contextManagement);
    map['decision_strategy'] = Variable<String>(decisionStrategy);
    map['response_style'] = Variable<String>(responseStyle);
    map['error_handling'] = Variable<String>(errorHandling);
    map['delegation_strategy'] = Variable<String>(delegationStrategy);
    map['temperature'] = Variable<double>(temperature);
    map['top_p'] = Variable<double>(topP);
    map['max_tokens'] = Variable<int>(maxTokens);
    map['tool_calling_enabled'] = Variable<bool>(toolCallingEnabled);
    map['memory_retrieval_mode'] = Variable<String>(memoryRetrievalMode);
    map['memory_retention_policy'] = Variable<String>(memoryRetentionPolicy);
    map['schedule_mode'] = Variable<String>(scheduleMode);
    map['schedule_expression'] = Variable<String>(scheduleExpression);
    map['is_local_model'] = Variable<bool>(isLocalModel);
    map['api_credential_ref'] = Variable<String>(apiCredentialRef);
    return map;
  }

  AgentBrainsCompanion toCompanion(bool nullToAbsent) {
    return AgentBrainsCompanion(
      agentId: Value(agentId),
      provider: Value(provider),
      modelName: Value(modelName),
      fallbackModel: Value(fallbackModel),
      primaryModelId: primaryModelId == null && nullToAbsent
          ? const Value.absent()
          : Value(primaryModelId),
      fallbackModelId: fallbackModelId == null && nullToAbsent
          ? const Value.absent()
          : Value(fallbackModelId),
      reasoningMode: Value(reasoningMode),
      planningBehavior: Value(planningBehavior),
      taskDecomposition: Value(taskDecomposition),
      contextManagement: Value(contextManagement),
      decisionStrategy: Value(decisionStrategy),
      responseStyle: Value(responseStyle),
      errorHandling: Value(errorHandling),
      delegationStrategy: Value(delegationStrategy),
      temperature: Value(temperature),
      topP: Value(topP),
      maxTokens: Value(maxTokens),
      toolCallingEnabled: Value(toolCallingEnabled),
      memoryRetrievalMode: Value(memoryRetrievalMode),
      memoryRetentionPolicy: Value(memoryRetentionPolicy),
      scheduleMode: Value(scheduleMode),
      scheduleExpression: Value(scheduleExpression),
      isLocalModel: Value(isLocalModel),
      apiCredentialRef: Value(apiCredentialRef),
    );
  }

  factory AgentBrainRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AgentBrainRow(
      agentId: serializer.fromJson<String>(json['agentId']),
      provider: serializer.fromJson<String>(json['provider']),
      modelName: serializer.fromJson<String>(json['modelName']),
      fallbackModel: serializer.fromJson<String>(json['fallbackModel']),
      primaryModelId: serializer.fromJson<String?>(json['primaryModelId']),
      fallbackModelId: serializer.fromJson<String?>(json['fallbackModelId']),
      reasoningMode: serializer.fromJson<String>(json['reasoningMode']),
      planningBehavior: serializer.fromJson<String>(json['planningBehavior']),
      taskDecomposition: serializer.fromJson<String>(json['taskDecomposition']),
      contextManagement: serializer.fromJson<String>(json['contextManagement']),
      decisionStrategy: serializer.fromJson<String>(json['decisionStrategy']),
      responseStyle: serializer.fromJson<String>(json['responseStyle']),
      errorHandling: serializer.fromJson<String>(json['errorHandling']),
      delegationStrategy: serializer.fromJson<String>(
        json['delegationStrategy'],
      ),
      temperature: serializer.fromJson<double>(json['temperature']),
      topP: serializer.fromJson<double>(json['topP']),
      maxTokens: serializer.fromJson<int>(json['maxTokens']),
      toolCallingEnabled: serializer.fromJson<bool>(json['toolCallingEnabled']),
      memoryRetrievalMode: serializer.fromJson<String>(
        json['memoryRetrievalMode'],
      ),
      memoryRetentionPolicy: serializer.fromJson<String>(
        json['memoryRetentionPolicy'],
      ),
      scheduleMode: serializer.fromJson<String>(json['scheduleMode']),
      scheduleExpression: serializer.fromJson<String>(
        json['scheduleExpression'],
      ),
      isLocalModel: serializer.fromJson<bool>(json['isLocalModel']),
      apiCredentialRef: serializer.fromJson<String>(json['apiCredentialRef']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'agentId': serializer.toJson<String>(agentId),
      'provider': serializer.toJson<String>(provider),
      'modelName': serializer.toJson<String>(modelName),
      'fallbackModel': serializer.toJson<String>(fallbackModel),
      'primaryModelId': serializer.toJson<String?>(primaryModelId),
      'fallbackModelId': serializer.toJson<String?>(fallbackModelId),
      'reasoningMode': serializer.toJson<String>(reasoningMode),
      'planningBehavior': serializer.toJson<String>(planningBehavior),
      'taskDecomposition': serializer.toJson<String>(taskDecomposition),
      'contextManagement': serializer.toJson<String>(contextManagement),
      'decisionStrategy': serializer.toJson<String>(decisionStrategy),
      'responseStyle': serializer.toJson<String>(responseStyle),
      'errorHandling': serializer.toJson<String>(errorHandling),
      'delegationStrategy': serializer.toJson<String>(delegationStrategy),
      'temperature': serializer.toJson<double>(temperature),
      'topP': serializer.toJson<double>(topP),
      'maxTokens': serializer.toJson<int>(maxTokens),
      'toolCallingEnabled': serializer.toJson<bool>(toolCallingEnabled),
      'memoryRetrievalMode': serializer.toJson<String>(memoryRetrievalMode),
      'memoryRetentionPolicy': serializer.toJson<String>(memoryRetentionPolicy),
      'scheduleMode': serializer.toJson<String>(scheduleMode),
      'scheduleExpression': serializer.toJson<String>(scheduleExpression),
      'isLocalModel': serializer.toJson<bool>(isLocalModel),
      'apiCredentialRef': serializer.toJson<String>(apiCredentialRef),
    };
  }

  AgentBrainRow copyWith({
    String? agentId,
    String? provider,
    String? modelName,
    String? fallbackModel,
    Value<String?> primaryModelId = const Value.absent(),
    Value<String?> fallbackModelId = const Value.absent(),
    String? reasoningMode,
    String? planningBehavior,
    String? taskDecomposition,
    String? contextManagement,
    String? decisionStrategy,
    String? responseStyle,
    String? errorHandling,
    String? delegationStrategy,
    double? temperature,
    double? topP,
    int? maxTokens,
    bool? toolCallingEnabled,
    String? memoryRetrievalMode,
    String? memoryRetentionPolicy,
    String? scheduleMode,
    String? scheduleExpression,
    bool? isLocalModel,
    String? apiCredentialRef,
  }) => AgentBrainRow(
    agentId: agentId ?? this.agentId,
    provider: provider ?? this.provider,
    modelName: modelName ?? this.modelName,
    fallbackModel: fallbackModel ?? this.fallbackModel,
    primaryModelId: primaryModelId.present
        ? primaryModelId.value
        : this.primaryModelId,
    fallbackModelId: fallbackModelId.present
        ? fallbackModelId.value
        : this.fallbackModelId,
    reasoningMode: reasoningMode ?? this.reasoningMode,
    planningBehavior: planningBehavior ?? this.planningBehavior,
    taskDecomposition: taskDecomposition ?? this.taskDecomposition,
    contextManagement: contextManagement ?? this.contextManagement,
    decisionStrategy: decisionStrategy ?? this.decisionStrategy,
    responseStyle: responseStyle ?? this.responseStyle,
    errorHandling: errorHandling ?? this.errorHandling,
    delegationStrategy: delegationStrategy ?? this.delegationStrategy,
    temperature: temperature ?? this.temperature,
    topP: topP ?? this.topP,
    maxTokens: maxTokens ?? this.maxTokens,
    toolCallingEnabled: toolCallingEnabled ?? this.toolCallingEnabled,
    memoryRetrievalMode: memoryRetrievalMode ?? this.memoryRetrievalMode,
    memoryRetentionPolicy: memoryRetentionPolicy ?? this.memoryRetentionPolicy,
    scheduleMode: scheduleMode ?? this.scheduleMode,
    scheduleExpression: scheduleExpression ?? this.scheduleExpression,
    isLocalModel: isLocalModel ?? this.isLocalModel,
    apiCredentialRef: apiCredentialRef ?? this.apiCredentialRef,
  );
  AgentBrainRow copyWithCompanion(AgentBrainsCompanion data) {
    return AgentBrainRow(
      agentId: data.agentId.present ? data.agentId.value : this.agentId,
      provider: data.provider.present ? data.provider.value : this.provider,
      modelName: data.modelName.present ? data.modelName.value : this.modelName,
      fallbackModel: data.fallbackModel.present
          ? data.fallbackModel.value
          : this.fallbackModel,
      primaryModelId: data.primaryModelId.present
          ? data.primaryModelId.value
          : this.primaryModelId,
      fallbackModelId: data.fallbackModelId.present
          ? data.fallbackModelId.value
          : this.fallbackModelId,
      reasoningMode: data.reasoningMode.present
          ? data.reasoningMode.value
          : this.reasoningMode,
      planningBehavior: data.planningBehavior.present
          ? data.planningBehavior.value
          : this.planningBehavior,
      taskDecomposition: data.taskDecomposition.present
          ? data.taskDecomposition.value
          : this.taskDecomposition,
      contextManagement: data.contextManagement.present
          ? data.contextManagement.value
          : this.contextManagement,
      decisionStrategy: data.decisionStrategy.present
          ? data.decisionStrategy.value
          : this.decisionStrategy,
      responseStyle: data.responseStyle.present
          ? data.responseStyle.value
          : this.responseStyle,
      errorHandling: data.errorHandling.present
          ? data.errorHandling.value
          : this.errorHandling,
      delegationStrategy: data.delegationStrategy.present
          ? data.delegationStrategy.value
          : this.delegationStrategy,
      temperature: data.temperature.present
          ? data.temperature.value
          : this.temperature,
      topP: data.topP.present ? data.topP.value : this.topP,
      maxTokens: data.maxTokens.present ? data.maxTokens.value : this.maxTokens,
      toolCallingEnabled: data.toolCallingEnabled.present
          ? data.toolCallingEnabled.value
          : this.toolCallingEnabled,
      memoryRetrievalMode: data.memoryRetrievalMode.present
          ? data.memoryRetrievalMode.value
          : this.memoryRetrievalMode,
      memoryRetentionPolicy: data.memoryRetentionPolicy.present
          ? data.memoryRetentionPolicy.value
          : this.memoryRetentionPolicy,
      scheduleMode: data.scheduleMode.present
          ? data.scheduleMode.value
          : this.scheduleMode,
      scheduleExpression: data.scheduleExpression.present
          ? data.scheduleExpression.value
          : this.scheduleExpression,
      isLocalModel: data.isLocalModel.present
          ? data.isLocalModel.value
          : this.isLocalModel,
      apiCredentialRef: data.apiCredentialRef.present
          ? data.apiCredentialRef.value
          : this.apiCredentialRef,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AgentBrainRow(')
          ..write('agentId: $agentId, ')
          ..write('provider: $provider, ')
          ..write('modelName: $modelName, ')
          ..write('fallbackModel: $fallbackModel, ')
          ..write('primaryModelId: $primaryModelId, ')
          ..write('fallbackModelId: $fallbackModelId, ')
          ..write('reasoningMode: $reasoningMode, ')
          ..write('planningBehavior: $planningBehavior, ')
          ..write('taskDecomposition: $taskDecomposition, ')
          ..write('contextManagement: $contextManagement, ')
          ..write('decisionStrategy: $decisionStrategy, ')
          ..write('responseStyle: $responseStyle, ')
          ..write('errorHandling: $errorHandling, ')
          ..write('delegationStrategy: $delegationStrategy, ')
          ..write('temperature: $temperature, ')
          ..write('topP: $topP, ')
          ..write('maxTokens: $maxTokens, ')
          ..write('toolCallingEnabled: $toolCallingEnabled, ')
          ..write('memoryRetrievalMode: $memoryRetrievalMode, ')
          ..write('memoryRetentionPolicy: $memoryRetentionPolicy, ')
          ..write('scheduleMode: $scheduleMode, ')
          ..write('scheduleExpression: $scheduleExpression, ')
          ..write('isLocalModel: $isLocalModel, ')
          ..write('apiCredentialRef: $apiCredentialRef')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    agentId,
    provider,
    modelName,
    fallbackModel,
    primaryModelId,
    fallbackModelId,
    reasoningMode,
    planningBehavior,
    taskDecomposition,
    contextManagement,
    decisionStrategy,
    responseStyle,
    errorHandling,
    delegationStrategy,
    temperature,
    topP,
    maxTokens,
    toolCallingEnabled,
    memoryRetrievalMode,
    memoryRetentionPolicy,
    scheduleMode,
    scheduleExpression,
    isLocalModel,
    apiCredentialRef,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentBrainRow &&
          other.agentId == this.agentId &&
          other.provider == this.provider &&
          other.modelName == this.modelName &&
          other.fallbackModel == this.fallbackModel &&
          other.primaryModelId == this.primaryModelId &&
          other.fallbackModelId == this.fallbackModelId &&
          other.reasoningMode == this.reasoningMode &&
          other.planningBehavior == this.planningBehavior &&
          other.taskDecomposition == this.taskDecomposition &&
          other.contextManagement == this.contextManagement &&
          other.decisionStrategy == this.decisionStrategy &&
          other.responseStyle == this.responseStyle &&
          other.errorHandling == this.errorHandling &&
          other.delegationStrategy == this.delegationStrategy &&
          other.temperature == this.temperature &&
          other.topP == this.topP &&
          other.maxTokens == this.maxTokens &&
          other.toolCallingEnabled == this.toolCallingEnabled &&
          other.memoryRetrievalMode == this.memoryRetrievalMode &&
          other.memoryRetentionPolicy == this.memoryRetentionPolicy &&
          other.scheduleMode == this.scheduleMode &&
          other.scheduleExpression == this.scheduleExpression &&
          other.isLocalModel == this.isLocalModel &&
          other.apiCredentialRef == this.apiCredentialRef);
}

class AgentBrainsCompanion extends UpdateCompanion<AgentBrainRow> {
  final Value<String> agentId;
  final Value<String> provider;
  final Value<String> modelName;
  final Value<String> fallbackModel;
  final Value<String?> primaryModelId;
  final Value<String?> fallbackModelId;
  final Value<String> reasoningMode;
  final Value<String> planningBehavior;
  final Value<String> taskDecomposition;
  final Value<String> contextManagement;
  final Value<String> decisionStrategy;
  final Value<String> responseStyle;
  final Value<String> errorHandling;
  final Value<String> delegationStrategy;
  final Value<double> temperature;
  final Value<double> topP;
  final Value<int> maxTokens;
  final Value<bool> toolCallingEnabled;
  final Value<String> memoryRetrievalMode;
  final Value<String> memoryRetentionPolicy;
  final Value<String> scheduleMode;
  final Value<String> scheduleExpression;
  final Value<bool> isLocalModel;
  final Value<String> apiCredentialRef;
  final Value<int> rowid;
  const AgentBrainsCompanion({
    this.agentId = const Value.absent(),
    this.provider = const Value.absent(),
    this.modelName = const Value.absent(),
    this.fallbackModel = const Value.absent(),
    this.primaryModelId = const Value.absent(),
    this.fallbackModelId = const Value.absent(),
    this.reasoningMode = const Value.absent(),
    this.planningBehavior = const Value.absent(),
    this.taskDecomposition = const Value.absent(),
    this.contextManagement = const Value.absent(),
    this.decisionStrategy = const Value.absent(),
    this.responseStyle = const Value.absent(),
    this.errorHandling = const Value.absent(),
    this.delegationStrategy = const Value.absent(),
    this.temperature = const Value.absent(),
    this.topP = const Value.absent(),
    this.maxTokens = const Value.absent(),
    this.toolCallingEnabled = const Value.absent(),
    this.memoryRetrievalMode = const Value.absent(),
    this.memoryRetentionPolicy = const Value.absent(),
    this.scheduleMode = const Value.absent(),
    this.scheduleExpression = const Value.absent(),
    this.isLocalModel = const Value.absent(),
    this.apiCredentialRef = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentBrainsCompanion.insert({
    required String agentId,
    this.provider = const Value.absent(),
    this.modelName = const Value.absent(),
    this.fallbackModel = const Value.absent(),
    this.primaryModelId = const Value.absent(),
    this.fallbackModelId = const Value.absent(),
    this.reasoningMode = const Value.absent(),
    this.planningBehavior = const Value.absent(),
    this.taskDecomposition = const Value.absent(),
    this.contextManagement = const Value.absent(),
    this.decisionStrategy = const Value.absent(),
    this.responseStyle = const Value.absent(),
    this.errorHandling = const Value.absent(),
    this.delegationStrategy = const Value.absent(),
    this.temperature = const Value.absent(),
    this.topP = const Value.absent(),
    this.maxTokens = const Value.absent(),
    this.toolCallingEnabled = const Value.absent(),
    this.memoryRetrievalMode = const Value.absent(),
    this.memoryRetentionPolicy = const Value.absent(),
    this.scheduleMode = const Value.absent(),
    this.scheduleExpression = const Value.absent(),
    this.isLocalModel = const Value.absent(),
    this.apiCredentialRef = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : agentId = Value(agentId);
  static Insertable<AgentBrainRow> custom({
    Expression<String>? agentId,
    Expression<String>? provider,
    Expression<String>? modelName,
    Expression<String>? fallbackModel,
    Expression<String>? primaryModelId,
    Expression<String>? fallbackModelId,
    Expression<String>? reasoningMode,
    Expression<String>? planningBehavior,
    Expression<String>? taskDecomposition,
    Expression<String>? contextManagement,
    Expression<String>? decisionStrategy,
    Expression<String>? responseStyle,
    Expression<String>? errorHandling,
    Expression<String>? delegationStrategy,
    Expression<double>? temperature,
    Expression<double>? topP,
    Expression<int>? maxTokens,
    Expression<bool>? toolCallingEnabled,
    Expression<String>? memoryRetrievalMode,
    Expression<String>? memoryRetentionPolicy,
    Expression<String>? scheduleMode,
    Expression<String>? scheduleExpression,
    Expression<bool>? isLocalModel,
    Expression<String>? apiCredentialRef,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (agentId != null) 'agent_id': agentId,
      if (provider != null) 'provider': provider,
      if (modelName != null) 'model_name': modelName,
      if (fallbackModel != null) 'fallback_model': fallbackModel,
      if (primaryModelId != null) 'primary_model_id': primaryModelId,
      if (fallbackModelId != null) 'fallback_model_id': fallbackModelId,
      if (reasoningMode != null) 'reasoning_mode': reasoningMode,
      if (planningBehavior != null) 'planning_behavior': planningBehavior,
      if (taskDecomposition != null) 'task_decomposition': taskDecomposition,
      if (contextManagement != null) 'context_management': contextManagement,
      if (decisionStrategy != null) 'decision_strategy': decisionStrategy,
      if (responseStyle != null) 'response_style': responseStyle,
      if (errorHandling != null) 'error_handling': errorHandling,
      if (delegationStrategy != null) 'delegation_strategy': delegationStrategy,
      if (temperature != null) 'temperature': temperature,
      if (topP != null) 'top_p': topP,
      if (maxTokens != null) 'max_tokens': maxTokens,
      if (toolCallingEnabled != null)
        'tool_calling_enabled': toolCallingEnabled,
      if (memoryRetrievalMode != null)
        'memory_retrieval_mode': memoryRetrievalMode,
      if (memoryRetentionPolicy != null)
        'memory_retention_policy': memoryRetentionPolicy,
      if (scheduleMode != null) 'schedule_mode': scheduleMode,
      if (scheduleExpression != null) 'schedule_expression': scheduleExpression,
      if (isLocalModel != null) 'is_local_model': isLocalModel,
      if (apiCredentialRef != null) 'api_credential_ref': apiCredentialRef,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AgentBrainsCompanion copyWith({
    Value<String>? agentId,
    Value<String>? provider,
    Value<String>? modelName,
    Value<String>? fallbackModel,
    Value<String?>? primaryModelId,
    Value<String?>? fallbackModelId,
    Value<String>? reasoningMode,
    Value<String>? planningBehavior,
    Value<String>? taskDecomposition,
    Value<String>? contextManagement,
    Value<String>? decisionStrategy,
    Value<String>? responseStyle,
    Value<String>? errorHandling,
    Value<String>? delegationStrategy,
    Value<double>? temperature,
    Value<double>? topP,
    Value<int>? maxTokens,
    Value<bool>? toolCallingEnabled,
    Value<String>? memoryRetrievalMode,
    Value<String>? memoryRetentionPolicy,
    Value<String>? scheduleMode,
    Value<String>? scheduleExpression,
    Value<bool>? isLocalModel,
    Value<String>? apiCredentialRef,
    Value<int>? rowid,
  }) {
    return AgentBrainsCompanion(
      agentId: agentId ?? this.agentId,
      provider: provider ?? this.provider,
      modelName: modelName ?? this.modelName,
      fallbackModel: fallbackModel ?? this.fallbackModel,
      primaryModelId: primaryModelId ?? this.primaryModelId,
      fallbackModelId: fallbackModelId ?? this.fallbackModelId,
      reasoningMode: reasoningMode ?? this.reasoningMode,
      planningBehavior: planningBehavior ?? this.planningBehavior,
      taskDecomposition: taskDecomposition ?? this.taskDecomposition,
      contextManagement: contextManagement ?? this.contextManagement,
      decisionStrategy: decisionStrategy ?? this.decisionStrategy,
      responseStyle: responseStyle ?? this.responseStyle,
      errorHandling: errorHandling ?? this.errorHandling,
      delegationStrategy: delegationStrategy ?? this.delegationStrategy,
      temperature: temperature ?? this.temperature,
      topP: topP ?? this.topP,
      maxTokens: maxTokens ?? this.maxTokens,
      toolCallingEnabled: toolCallingEnabled ?? this.toolCallingEnabled,
      memoryRetrievalMode: memoryRetrievalMode ?? this.memoryRetrievalMode,
      memoryRetentionPolicy:
          memoryRetentionPolicy ?? this.memoryRetentionPolicy,
      scheduleMode: scheduleMode ?? this.scheduleMode,
      scheduleExpression: scheduleExpression ?? this.scheduleExpression,
      isLocalModel: isLocalModel ?? this.isLocalModel,
      apiCredentialRef: apiCredentialRef ?? this.apiCredentialRef,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (agentId.present) {
      map['agent_id'] = Variable<String>(agentId.value);
    }
    if (provider.present) {
      map['provider'] = Variable<String>(provider.value);
    }
    if (modelName.present) {
      map['model_name'] = Variable<String>(modelName.value);
    }
    if (fallbackModel.present) {
      map['fallback_model'] = Variable<String>(fallbackModel.value);
    }
    if (primaryModelId.present) {
      map['primary_model_id'] = Variable<String>(primaryModelId.value);
    }
    if (fallbackModelId.present) {
      map['fallback_model_id'] = Variable<String>(fallbackModelId.value);
    }
    if (reasoningMode.present) {
      map['reasoning_mode'] = Variable<String>(reasoningMode.value);
    }
    if (planningBehavior.present) {
      map['planning_behavior'] = Variable<String>(planningBehavior.value);
    }
    if (taskDecomposition.present) {
      map['task_decomposition'] = Variable<String>(taskDecomposition.value);
    }
    if (contextManagement.present) {
      map['context_management'] = Variable<String>(contextManagement.value);
    }
    if (decisionStrategy.present) {
      map['decision_strategy'] = Variable<String>(decisionStrategy.value);
    }
    if (responseStyle.present) {
      map['response_style'] = Variable<String>(responseStyle.value);
    }
    if (errorHandling.present) {
      map['error_handling'] = Variable<String>(errorHandling.value);
    }
    if (delegationStrategy.present) {
      map['delegation_strategy'] = Variable<String>(delegationStrategy.value);
    }
    if (temperature.present) {
      map['temperature'] = Variable<double>(temperature.value);
    }
    if (topP.present) {
      map['top_p'] = Variable<double>(topP.value);
    }
    if (maxTokens.present) {
      map['max_tokens'] = Variable<int>(maxTokens.value);
    }
    if (toolCallingEnabled.present) {
      map['tool_calling_enabled'] = Variable<bool>(toolCallingEnabled.value);
    }
    if (memoryRetrievalMode.present) {
      map['memory_retrieval_mode'] = Variable<String>(
        memoryRetrievalMode.value,
      );
    }
    if (memoryRetentionPolicy.present) {
      map['memory_retention_policy'] = Variable<String>(
        memoryRetentionPolicy.value,
      );
    }
    if (scheduleMode.present) {
      map['schedule_mode'] = Variable<String>(scheduleMode.value);
    }
    if (scheduleExpression.present) {
      map['schedule_expression'] = Variable<String>(scheduleExpression.value);
    }
    if (isLocalModel.present) {
      map['is_local_model'] = Variable<bool>(isLocalModel.value);
    }
    if (apiCredentialRef.present) {
      map['api_credential_ref'] = Variable<String>(apiCredentialRef.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AgentBrainsCompanion(')
          ..write('agentId: $agentId, ')
          ..write('provider: $provider, ')
          ..write('modelName: $modelName, ')
          ..write('fallbackModel: $fallbackModel, ')
          ..write('primaryModelId: $primaryModelId, ')
          ..write('fallbackModelId: $fallbackModelId, ')
          ..write('reasoningMode: $reasoningMode, ')
          ..write('planningBehavior: $planningBehavior, ')
          ..write('taskDecomposition: $taskDecomposition, ')
          ..write('contextManagement: $contextManagement, ')
          ..write('decisionStrategy: $decisionStrategy, ')
          ..write('responseStyle: $responseStyle, ')
          ..write('errorHandling: $errorHandling, ')
          ..write('delegationStrategy: $delegationStrategy, ')
          ..write('temperature: $temperature, ')
          ..write('topP: $topP, ')
          ..write('maxTokens: $maxTokens, ')
          ..write('toolCallingEnabled: $toolCallingEnabled, ')
          ..write('memoryRetrievalMode: $memoryRetrievalMode, ')
          ..write('memoryRetentionPolicy: $memoryRetentionPolicy, ')
          ..write('scheduleMode: $scheduleMode, ')
          ..write('scheduleExpression: $scheduleExpression, ')
          ..write('isLocalModel: $isLocalModel, ')
          ..write('apiCredentialRef: $apiCredentialRef, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AgentPermissionsTableTable extends AgentPermissionsTable
    with TableInfo<$AgentPermissionsTableTable, AgentPermissionsRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AgentPermissionsTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _agentIdMeta = const VerificationMeta(
    'agentId',
  );
  @override
  late final GeneratedColumn<String> agentId = GeneratedColumn<String>(
    'agent_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _readKnowledgeMeta = const VerificationMeta(
    'readKnowledge',
  );
  @override
  late final GeneratedColumn<bool> readKnowledge = GeneratedColumn<bool>(
    'read_knowledge',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("read_knowledge" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _executeToolsMeta = const VerificationMeta(
    'executeTools',
  );
  @override
  late final GeneratedColumn<bool> executeTools = GeneratedColumn<bool>(
    'execute_tools',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("execute_tools" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _canDelegateMeta = const VerificationMeta(
    'canDelegate',
  );
  @override
  late final GeneratedColumn<bool> canDelegate = GeneratedColumn<bool>(
    'can_delegate',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("can_delegate" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _canCommunicateMeta = const VerificationMeta(
    'canCommunicate',
  );
  @override
  late final GeneratedColumn<bool> canCommunicate = GeneratedColumn<bool>(
    'can_communicate',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("can_communicate" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _allowExternalNetworkMeta =
      const VerificationMeta('allowExternalNetwork');
  @override
  late final GeneratedColumn<bool> allowExternalNetwork = GeneratedColumn<bool>(
    'allow_external_network',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("allow_external_network" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _allowInboundInvocationMeta =
      const VerificationMeta('allowInboundInvocation');
  @override
  late final GeneratedColumn<bool> allowInboundInvocation =
      GeneratedColumn<bool>(
        'allow_inbound_invocation',
        aliasedName,
        false,
        type: DriftSqlType.bool,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("allow_inbound_invocation" IN (0, 1))',
        ),
        defaultValue: const Constant(true),
      );
  static const VerificationMeta _restrictToHierarchyMeta =
      const VerificationMeta('restrictToHierarchy');
  @override
  late final GeneratedColumn<bool> restrictToHierarchy = GeneratedColumn<bool>(
    'restrict_to_hierarchy',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("restrict_to_hierarchy" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _writeWorkspaceFilesMeta =
      const VerificationMeta('writeWorkspaceFiles');
  @override
  late final GeneratedColumn<bool> writeWorkspaceFiles = GeneratedColumn<bool>(
    'write_workspace_files',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("write_workspace_files" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _accessSharedKnowledgeMeta =
      const VerificationMeta('accessSharedKnowledge');
  @override
  late final GeneratedColumn<bool> accessSharedKnowledge =
      GeneratedColumn<bool>(
        'access_shared_knowledge',
        aliasedName,
        false,
        type: DriftSqlType.bool,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("access_shared_knowledge" IN (0, 1))',
        ),
        defaultValue: const Constant(true),
      );
  static const VerificationMeta _accessMemoryMeta = const VerificationMeta(
    'accessMemory',
  );
  @override
  late final GeneratedColumn<bool> accessMemory = GeneratedColumn<bool>(
    'access_memory',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("access_memory" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _allowToolWriteMeta = const VerificationMeta(
    'allowToolWrite',
  );
  @override
  late final GeneratedColumn<bool> allowToolWrite = GeneratedColumn<bool>(
    'allow_tool_write',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("allow_tool_write" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _allowToolDeleteMeta = const VerificationMeta(
    'allowToolDelete',
  );
  @override
  late final GeneratedColumn<bool> allowToolDelete = GeneratedColumn<bool>(
    'allow_tool_delete',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("allow_tool_delete" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _allowManualExecutionMeta =
      const VerificationMeta('allowManualExecution');
  @override
  late final GeneratedColumn<bool> allowManualExecution = GeneratedColumn<bool>(
    'allow_manual_execution',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("allow_manual_execution" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _allowScheduledExecutionMeta =
      const VerificationMeta('allowScheduledExecution');
  @override
  late final GeneratedColumn<bool> allowScheduledExecution =
      GeneratedColumn<bool>(
        'allow_scheduled_execution',
        aliasedName,
        false,
        type: DriftSqlType.bool,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("allow_scheduled_execution" IN (0, 1))',
        ),
        defaultValue: const Constant(false),
      );
  static const VerificationMeta _allowEventExecutionMeta =
      const VerificationMeta('allowEventExecution');
  @override
  late final GeneratedColumn<bool> allowEventExecution = GeneratedColumn<bool>(
    'allow_event_execution',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("allow_event_execution" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    agentId,
    readKnowledge,
    executeTools,
    canDelegate,
    canCommunicate,
    allowExternalNetwork,
    allowInboundInvocation,
    restrictToHierarchy,
    writeWorkspaceFiles,
    accessSharedKnowledge,
    accessMemory,
    allowToolWrite,
    allowToolDelete,
    allowManualExecution,
    allowScheduledExecution,
    allowEventExecution,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'agent_permissions_table';
  @override
  VerificationContext validateIntegrity(
    Insertable<AgentPermissionsRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('agent_id')) {
      context.handle(
        _agentIdMeta,
        agentId.isAcceptableOrUnknown(data['agent_id']!, _agentIdMeta),
      );
    } else if (isInserting) {
      context.missing(_agentIdMeta);
    }
    if (data.containsKey('read_knowledge')) {
      context.handle(
        _readKnowledgeMeta,
        readKnowledge.isAcceptableOrUnknown(
          data['read_knowledge']!,
          _readKnowledgeMeta,
        ),
      );
    }
    if (data.containsKey('execute_tools')) {
      context.handle(
        _executeToolsMeta,
        executeTools.isAcceptableOrUnknown(
          data['execute_tools']!,
          _executeToolsMeta,
        ),
      );
    }
    if (data.containsKey('can_delegate')) {
      context.handle(
        _canDelegateMeta,
        canDelegate.isAcceptableOrUnknown(
          data['can_delegate']!,
          _canDelegateMeta,
        ),
      );
    }
    if (data.containsKey('can_communicate')) {
      context.handle(
        _canCommunicateMeta,
        canCommunicate.isAcceptableOrUnknown(
          data['can_communicate']!,
          _canCommunicateMeta,
        ),
      );
    }
    if (data.containsKey('allow_external_network')) {
      context.handle(
        _allowExternalNetworkMeta,
        allowExternalNetwork.isAcceptableOrUnknown(
          data['allow_external_network']!,
          _allowExternalNetworkMeta,
        ),
      );
    }
    if (data.containsKey('allow_inbound_invocation')) {
      context.handle(
        _allowInboundInvocationMeta,
        allowInboundInvocation.isAcceptableOrUnknown(
          data['allow_inbound_invocation']!,
          _allowInboundInvocationMeta,
        ),
      );
    }
    if (data.containsKey('restrict_to_hierarchy')) {
      context.handle(
        _restrictToHierarchyMeta,
        restrictToHierarchy.isAcceptableOrUnknown(
          data['restrict_to_hierarchy']!,
          _restrictToHierarchyMeta,
        ),
      );
    }
    if (data.containsKey('write_workspace_files')) {
      context.handle(
        _writeWorkspaceFilesMeta,
        writeWorkspaceFiles.isAcceptableOrUnknown(
          data['write_workspace_files']!,
          _writeWorkspaceFilesMeta,
        ),
      );
    }
    if (data.containsKey('access_shared_knowledge')) {
      context.handle(
        _accessSharedKnowledgeMeta,
        accessSharedKnowledge.isAcceptableOrUnknown(
          data['access_shared_knowledge']!,
          _accessSharedKnowledgeMeta,
        ),
      );
    }
    if (data.containsKey('access_memory')) {
      context.handle(
        _accessMemoryMeta,
        accessMemory.isAcceptableOrUnknown(
          data['access_memory']!,
          _accessMemoryMeta,
        ),
      );
    }
    if (data.containsKey('allow_tool_write')) {
      context.handle(
        _allowToolWriteMeta,
        allowToolWrite.isAcceptableOrUnknown(
          data['allow_tool_write']!,
          _allowToolWriteMeta,
        ),
      );
    }
    if (data.containsKey('allow_tool_delete')) {
      context.handle(
        _allowToolDeleteMeta,
        allowToolDelete.isAcceptableOrUnknown(
          data['allow_tool_delete']!,
          _allowToolDeleteMeta,
        ),
      );
    }
    if (data.containsKey('allow_manual_execution')) {
      context.handle(
        _allowManualExecutionMeta,
        allowManualExecution.isAcceptableOrUnknown(
          data['allow_manual_execution']!,
          _allowManualExecutionMeta,
        ),
      );
    }
    if (data.containsKey('allow_scheduled_execution')) {
      context.handle(
        _allowScheduledExecutionMeta,
        allowScheduledExecution.isAcceptableOrUnknown(
          data['allow_scheduled_execution']!,
          _allowScheduledExecutionMeta,
        ),
      );
    }
    if (data.containsKey('allow_event_execution')) {
      context.handle(
        _allowEventExecutionMeta,
        allowEventExecution.isAcceptableOrUnknown(
          data['allow_event_execution']!,
          _allowEventExecutionMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {agentId};
  @override
  AgentPermissionsRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AgentPermissionsRow(
      agentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}agent_id'],
      )!,
      readKnowledge: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}read_knowledge'],
      )!,
      executeTools: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}execute_tools'],
      )!,
      canDelegate: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}can_delegate'],
      )!,
      canCommunicate: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}can_communicate'],
      )!,
      allowExternalNetwork: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}allow_external_network'],
      )!,
      allowInboundInvocation: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}allow_inbound_invocation'],
      )!,
      restrictToHierarchy: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}restrict_to_hierarchy'],
      )!,
      writeWorkspaceFiles: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}write_workspace_files'],
      )!,
      accessSharedKnowledge: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}access_shared_knowledge'],
      )!,
      accessMemory: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}access_memory'],
      )!,
      allowToolWrite: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}allow_tool_write'],
      )!,
      allowToolDelete: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}allow_tool_delete'],
      )!,
      allowManualExecution: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}allow_manual_execution'],
      )!,
      allowScheduledExecution: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}allow_scheduled_execution'],
      )!,
      allowEventExecution: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}allow_event_execution'],
      )!,
    );
  }

  @override
  $AgentPermissionsTableTable createAlias(String alias) {
    return $AgentPermissionsTableTable(attachedDatabase, alias);
  }
}

class AgentPermissionsRow extends DataClass
    implements Insertable<AgentPermissionsRow> {
  final String agentId;
  final bool readKnowledge;
  final bool executeTools;
  final bool canDelegate;
  final bool canCommunicate;
  final bool allowExternalNetwork;
  final bool allowInboundInvocation;
  final bool restrictToHierarchy;
  final bool writeWorkspaceFiles;
  final bool accessSharedKnowledge;
  final bool accessMemory;
  final bool allowToolWrite;
  final bool allowToolDelete;
  final bool allowManualExecution;
  final bool allowScheduledExecution;
  final bool allowEventExecution;
  const AgentPermissionsRow({
    required this.agentId,
    required this.readKnowledge,
    required this.executeTools,
    required this.canDelegate,
    required this.canCommunicate,
    required this.allowExternalNetwork,
    required this.allowInboundInvocation,
    required this.restrictToHierarchy,
    required this.writeWorkspaceFiles,
    required this.accessSharedKnowledge,
    required this.accessMemory,
    required this.allowToolWrite,
    required this.allowToolDelete,
    required this.allowManualExecution,
    required this.allowScheduledExecution,
    required this.allowEventExecution,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['agent_id'] = Variable<String>(agentId);
    map['read_knowledge'] = Variable<bool>(readKnowledge);
    map['execute_tools'] = Variable<bool>(executeTools);
    map['can_delegate'] = Variable<bool>(canDelegate);
    map['can_communicate'] = Variable<bool>(canCommunicate);
    map['allow_external_network'] = Variable<bool>(allowExternalNetwork);
    map['allow_inbound_invocation'] = Variable<bool>(allowInboundInvocation);
    map['restrict_to_hierarchy'] = Variable<bool>(restrictToHierarchy);
    map['write_workspace_files'] = Variable<bool>(writeWorkspaceFiles);
    map['access_shared_knowledge'] = Variable<bool>(accessSharedKnowledge);
    map['access_memory'] = Variable<bool>(accessMemory);
    map['allow_tool_write'] = Variable<bool>(allowToolWrite);
    map['allow_tool_delete'] = Variable<bool>(allowToolDelete);
    map['allow_manual_execution'] = Variable<bool>(allowManualExecution);
    map['allow_scheduled_execution'] = Variable<bool>(allowScheduledExecution);
    map['allow_event_execution'] = Variable<bool>(allowEventExecution);
    return map;
  }

  AgentPermissionsTableCompanion toCompanion(bool nullToAbsent) {
    return AgentPermissionsTableCompanion(
      agentId: Value(agentId),
      readKnowledge: Value(readKnowledge),
      executeTools: Value(executeTools),
      canDelegate: Value(canDelegate),
      canCommunicate: Value(canCommunicate),
      allowExternalNetwork: Value(allowExternalNetwork),
      allowInboundInvocation: Value(allowInboundInvocation),
      restrictToHierarchy: Value(restrictToHierarchy),
      writeWorkspaceFiles: Value(writeWorkspaceFiles),
      accessSharedKnowledge: Value(accessSharedKnowledge),
      accessMemory: Value(accessMemory),
      allowToolWrite: Value(allowToolWrite),
      allowToolDelete: Value(allowToolDelete),
      allowManualExecution: Value(allowManualExecution),
      allowScheduledExecution: Value(allowScheduledExecution),
      allowEventExecution: Value(allowEventExecution),
    );
  }

  factory AgentPermissionsRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AgentPermissionsRow(
      agentId: serializer.fromJson<String>(json['agentId']),
      readKnowledge: serializer.fromJson<bool>(json['readKnowledge']),
      executeTools: serializer.fromJson<bool>(json['executeTools']),
      canDelegate: serializer.fromJson<bool>(json['canDelegate']),
      canCommunicate: serializer.fromJson<bool>(json['canCommunicate']),
      allowExternalNetwork: serializer.fromJson<bool>(
        json['allowExternalNetwork'],
      ),
      allowInboundInvocation: serializer.fromJson<bool>(
        json['allowInboundInvocation'],
      ),
      restrictToHierarchy: serializer.fromJson<bool>(
        json['restrictToHierarchy'],
      ),
      writeWorkspaceFiles: serializer.fromJson<bool>(
        json['writeWorkspaceFiles'],
      ),
      accessSharedKnowledge: serializer.fromJson<bool>(
        json['accessSharedKnowledge'],
      ),
      accessMemory: serializer.fromJson<bool>(json['accessMemory']),
      allowToolWrite: serializer.fromJson<bool>(json['allowToolWrite']),
      allowToolDelete: serializer.fromJson<bool>(json['allowToolDelete']),
      allowManualExecution: serializer.fromJson<bool>(
        json['allowManualExecution'],
      ),
      allowScheduledExecution: serializer.fromJson<bool>(
        json['allowScheduledExecution'],
      ),
      allowEventExecution: serializer.fromJson<bool>(
        json['allowEventExecution'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'agentId': serializer.toJson<String>(agentId),
      'readKnowledge': serializer.toJson<bool>(readKnowledge),
      'executeTools': serializer.toJson<bool>(executeTools),
      'canDelegate': serializer.toJson<bool>(canDelegate),
      'canCommunicate': serializer.toJson<bool>(canCommunicate),
      'allowExternalNetwork': serializer.toJson<bool>(allowExternalNetwork),
      'allowInboundInvocation': serializer.toJson<bool>(allowInboundInvocation),
      'restrictToHierarchy': serializer.toJson<bool>(restrictToHierarchy),
      'writeWorkspaceFiles': serializer.toJson<bool>(writeWorkspaceFiles),
      'accessSharedKnowledge': serializer.toJson<bool>(accessSharedKnowledge),
      'accessMemory': serializer.toJson<bool>(accessMemory),
      'allowToolWrite': serializer.toJson<bool>(allowToolWrite),
      'allowToolDelete': serializer.toJson<bool>(allowToolDelete),
      'allowManualExecution': serializer.toJson<bool>(allowManualExecution),
      'allowScheduledExecution': serializer.toJson<bool>(
        allowScheduledExecution,
      ),
      'allowEventExecution': serializer.toJson<bool>(allowEventExecution),
    };
  }

  AgentPermissionsRow copyWith({
    String? agentId,
    bool? readKnowledge,
    bool? executeTools,
    bool? canDelegate,
    bool? canCommunicate,
    bool? allowExternalNetwork,
    bool? allowInboundInvocation,
    bool? restrictToHierarchy,
    bool? writeWorkspaceFiles,
    bool? accessSharedKnowledge,
    bool? accessMemory,
    bool? allowToolWrite,
    bool? allowToolDelete,
    bool? allowManualExecution,
    bool? allowScheduledExecution,
    bool? allowEventExecution,
  }) => AgentPermissionsRow(
    agentId: agentId ?? this.agentId,
    readKnowledge: readKnowledge ?? this.readKnowledge,
    executeTools: executeTools ?? this.executeTools,
    canDelegate: canDelegate ?? this.canDelegate,
    canCommunicate: canCommunicate ?? this.canCommunicate,
    allowExternalNetwork: allowExternalNetwork ?? this.allowExternalNetwork,
    allowInboundInvocation:
        allowInboundInvocation ?? this.allowInboundInvocation,
    restrictToHierarchy: restrictToHierarchy ?? this.restrictToHierarchy,
    writeWorkspaceFiles: writeWorkspaceFiles ?? this.writeWorkspaceFiles,
    accessSharedKnowledge: accessSharedKnowledge ?? this.accessSharedKnowledge,
    accessMemory: accessMemory ?? this.accessMemory,
    allowToolWrite: allowToolWrite ?? this.allowToolWrite,
    allowToolDelete: allowToolDelete ?? this.allowToolDelete,
    allowManualExecution: allowManualExecution ?? this.allowManualExecution,
    allowScheduledExecution:
        allowScheduledExecution ?? this.allowScheduledExecution,
    allowEventExecution: allowEventExecution ?? this.allowEventExecution,
  );
  AgentPermissionsRow copyWithCompanion(AgentPermissionsTableCompanion data) {
    return AgentPermissionsRow(
      agentId: data.agentId.present ? data.agentId.value : this.agentId,
      readKnowledge: data.readKnowledge.present
          ? data.readKnowledge.value
          : this.readKnowledge,
      executeTools: data.executeTools.present
          ? data.executeTools.value
          : this.executeTools,
      canDelegate: data.canDelegate.present
          ? data.canDelegate.value
          : this.canDelegate,
      canCommunicate: data.canCommunicate.present
          ? data.canCommunicate.value
          : this.canCommunicate,
      allowExternalNetwork: data.allowExternalNetwork.present
          ? data.allowExternalNetwork.value
          : this.allowExternalNetwork,
      allowInboundInvocation: data.allowInboundInvocation.present
          ? data.allowInboundInvocation.value
          : this.allowInboundInvocation,
      restrictToHierarchy: data.restrictToHierarchy.present
          ? data.restrictToHierarchy.value
          : this.restrictToHierarchy,
      writeWorkspaceFiles: data.writeWorkspaceFiles.present
          ? data.writeWorkspaceFiles.value
          : this.writeWorkspaceFiles,
      accessSharedKnowledge: data.accessSharedKnowledge.present
          ? data.accessSharedKnowledge.value
          : this.accessSharedKnowledge,
      accessMemory: data.accessMemory.present
          ? data.accessMemory.value
          : this.accessMemory,
      allowToolWrite: data.allowToolWrite.present
          ? data.allowToolWrite.value
          : this.allowToolWrite,
      allowToolDelete: data.allowToolDelete.present
          ? data.allowToolDelete.value
          : this.allowToolDelete,
      allowManualExecution: data.allowManualExecution.present
          ? data.allowManualExecution.value
          : this.allowManualExecution,
      allowScheduledExecution: data.allowScheduledExecution.present
          ? data.allowScheduledExecution.value
          : this.allowScheduledExecution,
      allowEventExecution: data.allowEventExecution.present
          ? data.allowEventExecution.value
          : this.allowEventExecution,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AgentPermissionsRow(')
          ..write('agentId: $agentId, ')
          ..write('readKnowledge: $readKnowledge, ')
          ..write('executeTools: $executeTools, ')
          ..write('canDelegate: $canDelegate, ')
          ..write('canCommunicate: $canCommunicate, ')
          ..write('allowExternalNetwork: $allowExternalNetwork, ')
          ..write('allowInboundInvocation: $allowInboundInvocation, ')
          ..write('restrictToHierarchy: $restrictToHierarchy, ')
          ..write('writeWorkspaceFiles: $writeWorkspaceFiles, ')
          ..write('accessSharedKnowledge: $accessSharedKnowledge, ')
          ..write('accessMemory: $accessMemory, ')
          ..write('allowToolWrite: $allowToolWrite, ')
          ..write('allowToolDelete: $allowToolDelete, ')
          ..write('allowManualExecution: $allowManualExecution, ')
          ..write('allowScheduledExecution: $allowScheduledExecution, ')
          ..write('allowEventExecution: $allowEventExecution')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    agentId,
    readKnowledge,
    executeTools,
    canDelegate,
    canCommunicate,
    allowExternalNetwork,
    allowInboundInvocation,
    restrictToHierarchy,
    writeWorkspaceFiles,
    accessSharedKnowledge,
    accessMemory,
    allowToolWrite,
    allowToolDelete,
    allowManualExecution,
    allowScheduledExecution,
    allowEventExecution,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentPermissionsRow &&
          other.agentId == this.agentId &&
          other.readKnowledge == this.readKnowledge &&
          other.executeTools == this.executeTools &&
          other.canDelegate == this.canDelegate &&
          other.canCommunicate == this.canCommunicate &&
          other.allowExternalNetwork == this.allowExternalNetwork &&
          other.allowInboundInvocation == this.allowInboundInvocation &&
          other.restrictToHierarchy == this.restrictToHierarchy &&
          other.writeWorkspaceFiles == this.writeWorkspaceFiles &&
          other.accessSharedKnowledge == this.accessSharedKnowledge &&
          other.accessMemory == this.accessMemory &&
          other.allowToolWrite == this.allowToolWrite &&
          other.allowToolDelete == this.allowToolDelete &&
          other.allowManualExecution == this.allowManualExecution &&
          other.allowScheduledExecution == this.allowScheduledExecution &&
          other.allowEventExecution == this.allowEventExecution);
}

class AgentPermissionsTableCompanion
    extends UpdateCompanion<AgentPermissionsRow> {
  final Value<String> agentId;
  final Value<bool> readKnowledge;
  final Value<bool> executeTools;
  final Value<bool> canDelegate;
  final Value<bool> canCommunicate;
  final Value<bool> allowExternalNetwork;
  final Value<bool> allowInboundInvocation;
  final Value<bool> restrictToHierarchy;
  final Value<bool> writeWorkspaceFiles;
  final Value<bool> accessSharedKnowledge;
  final Value<bool> accessMemory;
  final Value<bool> allowToolWrite;
  final Value<bool> allowToolDelete;
  final Value<bool> allowManualExecution;
  final Value<bool> allowScheduledExecution;
  final Value<bool> allowEventExecution;
  final Value<int> rowid;
  const AgentPermissionsTableCompanion({
    this.agentId = const Value.absent(),
    this.readKnowledge = const Value.absent(),
    this.executeTools = const Value.absent(),
    this.canDelegate = const Value.absent(),
    this.canCommunicate = const Value.absent(),
    this.allowExternalNetwork = const Value.absent(),
    this.allowInboundInvocation = const Value.absent(),
    this.restrictToHierarchy = const Value.absent(),
    this.writeWorkspaceFiles = const Value.absent(),
    this.accessSharedKnowledge = const Value.absent(),
    this.accessMemory = const Value.absent(),
    this.allowToolWrite = const Value.absent(),
    this.allowToolDelete = const Value.absent(),
    this.allowManualExecution = const Value.absent(),
    this.allowScheduledExecution = const Value.absent(),
    this.allowEventExecution = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentPermissionsTableCompanion.insert({
    required String agentId,
    this.readKnowledge = const Value.absent(),
    this.executeTools = const Value.absent(),
    this.canDelegate = const Value.absent(),
    this.canCommunicate = const Value.absent(),
    this.allowExternalNetwork = const Value.absent(),
    this.allowInboundInvocation = const Value.absent(),
    this.restrictToHierarchy = const Value.absent(),
    this.writeWorkspaceFiles = const Value.absent(),
    this.accessSharedKnowledge = const Value.absent(),
    this.accessMemory = const Value.absent(),
    this.allowToolWrite = const Value.absent(),
    this.allowToolDelete = const Value.absent(),
    this.allowManualExecution = const Value.absent(),
    this.allowScheduledExecution = const Value.absent(),
    this.allowEventExecution = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : agentId = Value(agentId);
  static Insertable<AgentPermissionsRow> custom({
    Expression<String>? agentId,
    Expression<bool>? readKnowledge,
    Expression<bool>? executeTools,
    Expression<bool>? canDelegate,
    Expression<bool>? canCommunicate,
    Expression<bool>? allowExternalNetwork,
    Expression<bool>? allowInboundInvocation,
    Expression<bool>? restrictToHierarchy,
    Expression<bool>? writeWorkspaceFiles,
    Expression<bool>? accessSharedKnowledge,
    Expression<bool>? accessMemory,
    Expression<bool>? allowToolWrite,
    Expression<bool>? allowToolDelete,
    Expression<bool>? allowManualExecution,
    Expression<bool>? allowScheduledExecution,
    Expression<bool>? allowEventExecution,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (agentId != null) 'agent_id': agentId,
      if (readKnowledge != null) 'read_knowledge': readKnowledge,
      if (executeTools != null) 'execute_tools': executeTools,
      if (canDelegate != null) 'can_delegate': canDelegate,
      if (canCommunicate != null) 'can_communicate': canCommunicate,
      if (allowExternalNetwork != null)
        'allow_external_network': allowExternalNetwork,
      if (allowInboundInvocation != null)
        'allow_inbound_invocation': allowInboundInvocation,
      if (restrictToHierarchy != null)
        'restrict_to_hierarchy': restrictToHierarchy,
      if (writeWorkspaceFiles != null)
        'write_workspace_files': writeWorkspaceFiles,
      if (accessSharedKnowledge != null)
        'access_shared_knowledge': accessSharedKnowledge,
      if (accessMemory != null) 'access_memory': accessMemory,
      if (allowToolWrite != null) 'allow_tool_write': allowToolWrite,
      if (allowToolDelete != null) 'allow_tool_delete': allowToolDelete,
      if (allowManualExecution != null)
        'allow_manual_execution': allowManualExecution,
      if (allowScheduledExecution != null)
        'allow_scheduled_execution': allowScheduledExecution,
      if (allowEventExecution != null)
        'allow_event_execution': allowEventExecution,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AgentPermissionsTableCompanion copyWith({
    Value<String>? agentId,
    Value<bool>? readKnowledge,
    Value<bool>? executeTools,
    Value<bool>? canDelegate,
    Value<bool>? canCommunicate,
    Value<bool>? allowExternalNetwork,
    Value<bool>? allowInboundInvocation,
    Value<bool>? restrictToHierarchy,
    Value<bool>? writeWorkspaceFiles,
    Value<bool>? accessSharedKnowledge,
    Value<bool>? accessMemory,
    Value<bool>? allowToolWrite,
    Value<bool>? allowToolDelete,
    Value<bool>? allowManualExecution,
    Value<bool>? allowScheduledExecution,
    Value<bool>? allowEventExecution,
    Value<int>? rowid,
  }) {
    return AgentPermissionsTableCompanion(
      agentId: agentId ?? this.agentId,
      readKnowledge: readKnowledge ?? this.readKnowledge,
      executeTools: executeTools ?? this.executeTools,
      canDelegate: canDelegate ?? this.canDelegate,
      canCommunicate: canCommunicate ?? this.canCommunicate,
      allowExternalNetwork: allowExternalNetwork ?? this.allowExternalNetwork,
      allowInboundInvocation:
          allowInboundInvocation ?? this.allowInboundInvocation,
      restrictToHierarchy: restrictToHierarchy ?? this.restrictToHierarchy,
      writeWorkspaceFiles: writeWorkspaceFiles ?? this.writeWorkspaceFiles,
      accessSharedKnowledge:
          accessSharedKnowledge ?? this.accessSharedKnowledge,
      accessMemory: accessMemory ?? this.accessMemory,
      allowToolWrite: allowToolWrite ?? this.allowToolWrite,
      allowToolDelete: allowToolDelete ?? this.allowToolDelete,
      allowManualExecution: allowManualExecution ?? this.allowManualExecution,
      allowScheduledExecution:
          allowScheduledExecution ?? this.allowScheduledExecution,
      allowEventExecution: allowEventExecution ?? this.allowEventExecution,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (agentId.present) {
      map['agent_id'] = Variable<String>(agentId.value);
    }
    if (readKnowledge.present) {
      map['read_knowledge'] = Variable<bool>(readKnowledge.value);
    }
    if (executeTools.present) {
      map['execute_tools'] = Variable<bool>(executeTools.value);
    }
    if (canDelegate.present) {
      map['can_delegate'] = Variable<bool>(canDelegate.value);
    }
    if (canCommunicate.present) {
      map['can_communicate'] = Variable<bool>(canCommunicate.value);
    }
    if (allowExternalNetwork.present) {
      map['allow_external_network'] = Variable<bool>(
        allowExternalNetwork.value,
      );
    }
    if (allowInboundInvocation.present) {
      map['allow_inbound_invocation'] = Variable<bool>(
        allowInboundInvocation.value,
      );
    }
    if (restrictToHierarchy.present) {
      map['restrict_to_hierarchy'] = Variable<bool>(restrictToHierarchy.value);
    }
    if (writeWorkspaceFiles.present) {
      map['write_workspace_files'] = Variable<bool>(writeWorkspaceFiles.value);
    }
    if (accessSharedKnowledge.present) {
      map['access_shared_knowledge'] = Variable<bool>(
        accessSharedKnowledge.value,
      );
    }
    if (accessMemory.present) {
      map['access_memory'] = Variable<bool>(accessMemory.value);
    }
    if (allowToolWrite.present) {
      map['allow_tool_write'] = Variable<bool>(allowToolWrite.value);
    }
    if (allowToolDelete.present) {
      map['allow_tool_delete'] = Variable<bool>(allowToolDelete.value);
    }
    if (allowManualExecution.present) {
      map['allow_manual_execution'] = Variable<bool>(
        allowManualExecution.value,
      );
    }
    if (allowScheduledExecution.present) {
      map['allow_scheduled_execution'] = Variable<bool>(
        allowScheduledExecution.value,
      );
    }
    if (allowEventExecution.present) {
      map['allow_event_execution'] = Variable<bool>(allowEventExecution.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AgentPermissionsTableCompanion(')
          ..write('agentId: $agentId, ')
          ..write('readKnowledge: $readKnowledge, ')
          ..write('executeTools: $executeTools, ')
          ..write('canDelegate: $canDelegate, ')
          ..write('canCommunicate: $canCommunicate, ')
          ..write('allowExternalNetwork: $allowExternalNetwork, ')
          ..write('allowInboundInvocation: $allowInboundInvocation, ')
          ..write('restrictToHierarchy: $restrictToHierarchy, ')
          ..write('writeWorkspaceFiles: $writeWorkspaceFiles, ')
          ..write('accessSharedKnowledge: $accessSharedKnowledge, ')
          ..write('accessMemory: $accessMemory, ')
          ..write('allowToolWrite: $allowToolWrite, ')
          ..write('allowToolDelete: $allowToolDelete, ')
          ..write('allowManualExecution: $allowManualExecution, ')
          ..write('allowScheduledExecution: $allowScheduledExecution, ')
          ..write('allowEventExecution: $allowEventExecution, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AgentMemoriesTable extends AgentMemories
    with TableInfo<$AgentMemoriesTable, AgentMemoryRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AgentMemoriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _agentIdMeta = const VerificationMeta(
    'agentId',
  );
  @override
  late final GeneratedColumn<String> agentId = GeneratedColumn<String>(
    'agent_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentMeta = const VerificationMeta(
    'content',
  );
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
    'content',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _categoryMeta = const VerificationMeta(
    'category',
  );
  @override
  late final GeneratedColumn<String> category = GeneratedColumn<String>(
    'category',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tierMeta = const VerificationMeta('tier');
  @override
  late final GeneratedColumn<String> tier = GeneratedColumn<String>(
    'tier',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('long_term'),
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('Explicit'),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    agentId,
    title,
    content,
    category,
    tier,
    source,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'agent_memories';
  @override
  VerificationContext validateIntegrity(
    Insertable<AgentMemoryRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('agent_id')) {
      context.handle(
        _agentIdMeta,
        agentId.isAcceptableOrUnknown(data['agent_id']!, _agentIdMeta),
      );
    } else if (isInserting) {
      context.missing(_agentIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('content')) {
      context.handle(
        _contentMeta,
        content.isAcceptableOrUnknown(data['content']!, _contentMeta),
      );
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    if (data.containsKey('category')) {
      context.handle(
        _categoryMeta,
        category.isAcceptableOrUnknown(data['category']!, _categoryMeta),
      );
    } else if (isInserting) {
      context.missing(_categoryMeta);
    }
    if (data.containsKey('tier')) {
      context.handle(
        _tierMeta,
        tier.isAcceptableOrUnknown(data['tier']!, _tierMeta),
      );
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AgentMemoryRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AgentMemoryRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      agentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}agent_id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      content: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content'],
      )!,
      category: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category'],
      )!,
      tier: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tier'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      ),
    );
  }

  @override
  $AgentMemoriesTable createAlias(String alias) {
    return $AgentMemoriesTable(attachedDatabase, alias);
  }
}

class AgentMemoryRow extends DataClass implements Insertable<AgentMemoryRow> {
  final String id;
  final String agentId;
  final String title;
  final String content;
  final String category;
  final String tier;
  final String source;
  final int createdAt;
  final int? updatedAt;
  const AgentMemoryRow({
    required this.id,
    required this.agentId,
    required this.title,
    required this.content,
    required this.category,
    required this.tier,
    required this.source,
    required this.createdAt,
    this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['agent_id'] = Variable<String>(agentId);
    map['title'] = Variable<String>(title);
    map['content'] = Variable<String>(content);
    map['category'] = Variable<String>(category);
    map['tier'] = Variable<String>(tier);
    map['source'] = Variable<String>(source);
    map['created_at'] = Variable<int>(createdAt);
    if (!nullToAbsent || updatedAt != null) {
      map['updated_at'] = Variable<int>(updatedAt);
    }
    return map;
  }

  AgentMemoriesCompanion toCompanion(bool nullToAbsent) {
    return AgentMemoriesCompanion(
      id: Value(id),
      agentId: Value(agentId),
      title: Value(title),
      content: Value(content),
      category: Value(category),
      tier: Value(tier),
      source: Value(source),
      createdAt: Value(createdAt),
      updatedAt: updatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(updatedAt),
    );
  }

  factory AgentMemoryRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AgentMemoryRow(
      id: serializer.fromJson<String>(json['id']),
      agentId: serializer.fromJson<String>(json['agentId']),
      title: serializer.fromJson<String>(json['title']),
      content: serializer.fromJson<String>(json['content']),
      category: serializer.fromJson<String>(json['category']),
      tier: serializer.fromJson<String>(json['tier']),
      source: serializer.fromJson<String>(json['source']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int?>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'agentId': serializer.toJson<String>(agentId),
      'title': serializer.toJson<String>(title),
      'content': serializer.toJson<String>(content),
      'category': serializer.toJson<String>(category),
      'tier': serializer.toJson<String>(tier),
      'source': serializer.toJson<String>(source),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int?>(updatedAt),
    };
  }

  AgentMemoryRow copyWith({
    String? id,
    String? agentId,
    String? title,
    String? content,
    String? category,
    String? tier,
    String? source,
    int? createdAt,
    Value<int?> updatedAt = const Value.absent(),
  }) => AgentMemoryRow(
    id: id ?? this.id,
    agentId: agentId ?? this.agentId,
    title: title ?? this.title,
    content: content ?? this.content,
    category: category ?? this.category,
    tier: tier ?? this.tier,
    source: source ?? this.source,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt.present ? updatedAt.value : this.updatedAt,
  );
  AgentMemoryRow copyWithCompanion(AgentMemoriesCompanion data) {
    return AgentMemoryRow(
      id: data.id.present ? data.id.value : this.id,
      agentId: data.agentId.present ? data.agentId.value : this.agentId,
      title: data.title.present ? data.title.value : this.title,
      content: data.content.present ? data.content.value : this.content,
      category: data.category.present ? data.category.value : this.category,
      tier: data.tier.present ? data.tier.value : this.tier,
      source: data.source.present ? data.source.value : this.source,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AgentMemoryRow(')
          ..write('id: $id, ')
          ..write('agentId: $agentId, ')
          ..write('title: $title, ')
          ..write('content: $content, ')
          ..write('category: $category, ')
          ..write('tier: $tier, ')
          ..write('source: $source, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    agentId,
    title,
    content,
    category,
    tier,
    source,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentMemoryRow &&
          other.id == this.id &&
          other.agentId == this.agentId &&
          other.title == this.title &&
          other.content == this.content &&
          other.category == this.category &&
          other.tier == this.tier &&
          other.source == this.source &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class AgentMemoriesCompanion extends UpdateCompanion<AgentMemoryRow> {
  final Value<String> id;
  final Value<String> agentId;
  final Value<String> title;
  final Value<String> content;
  final Value<String> category;
  final Value<String> tier;
  final Value<String> source;
  final Value<int> createdAt;
  final Value<int?> updatedAt;
  final Value<int> rowid;
  const AgentMemoriesCompanion({
    this.id = const Value.absent(),
    this.agentId = const Value.absent(),
    this.title = const Value.absent(),
    this.content = const Value.absent(),
    this.category = const Value.absent(),
    this.tier = const Value.absent(),
    this.source = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentMemoriesCompanion.insert({
    required String id,
    required String agentId,
    required String title,
    required String content,
    required String category,
    this.tier = const Value.absent(),
    this.source = const Value.absent(),
    required int createdAt,
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       agentId = Value(agentId),
       title = Value(title),
       content = Value(content),
       category = Value(category),
       createdAt = Value(createdAt);
  static Insertable<AgentMemoryRow> custom({
    Expression<String>? id,
    Expression<String>? agentId,
    Expression<String>? title,
    Expression<String>? content,
    Expression<String>? category,
    Expression<String>? tier,
    Expression<String>? source,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (agentId != null) 'agent_id': agentId,
      if (title != null) 'title': title,
      if (content != null) 'content': content,
      if (category != null) 'category': category,
      if (tier != null) 'tier': tier,
      if (source != null) 'source': source,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AgentMemoriesCompanion copyWith({
    Value<String>? id,
    Value<String>? agentId,
    Value<String>? title,
    Value<String>? content,
    Value<String>? category,
    Value<String>? tier,
    Value<String>? source,
    Value<int>? createdAt,
    Value<int?>? updatedAt,
    Value<int>? rowid,
  }) {
    return AgentMemoriesCompanion(
      id: id ?? this.id,
      agentId: agentId ?? this.agentId,
      title: title ?? this.title,
      content: content ?? this.content,
      category: category ?? this.category,
      tier: tier ?? this.tier,
      source: source ?? this.source,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (agentId.present) {
      map['agent_id'] = Variable<String>(agentId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (category.present) {
      map['category'] = Variable<String>(category.value);
    }
    if (tier.present) {
      map['tier'] = Variable<String>(tier.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AgentMemoriesCompanion(')
          ..write('id: $id, ')
          ..write('agentId: $agentId, ')
          ..write('title: $title, ')
          ..write('content: $content, ')
          ..write('category: $category, ')
          ..write('tier: $tier, ')
          ..write('source: $source, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AgentConversationsTable extends AgentConversations
    with TableInfo<$AgentConversationsTable, AgentConversationRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AgentConversationsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _agentIdMeta = const VerificationMeta(
    'agentId',
  );
  @override
  late final GeneratedColumn<String> agentId = GeneratedColumn<String>(
    'agent_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _channelMeta = const VerificationMeta(
    'channel',
  );
  @override
  late final GeneratedColumn<String> channel = GeneratedColumn<String>(
    'channel',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('human'),
  );
  static const VerificationMeta _peerAgentIdMeta = const VerificationMeta(
    'peerAgentId',
  );
  @override
  late final GeneratedColumn<String> peerAgentId = GeneratedColumn<String>(
    'peer_agent_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    agentId,
    title,
    channel,
    peerAgentId,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'agent_conversations';
  @override
  VerificationContext validateIntegrity(
    Insertable<AgentConversationRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('agent_id')) {
      context.handle(
        _agentIdMeta,
        agentId.isAcceptableOrUnknown(data['agent_id']!, _agentIdMeta),
      );
    } else if (isInserting) {
      context.missing(_agentIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('channel')) {
      context.handle(
        _channelMeta,
        channel.isAcceptableOrUnknown(data['channel']!, _channelMeta),
      );
    }
    if (data.containsKey('peer_agent_id')) {
      context.handle(
        _peerAgentIdMeta,
        peerAgentId.isAcceptableOrUnknown(
          data['peer_agent_id']!,
          _peerAgentIdMeta,
        ),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AgentConversationRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AgentConversationRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      agentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}agent_id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      channel: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}channel'],
      )!,
      peerAgentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}peer_agent_id'],
      ),
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $AgentConversationsTable createAlias(String alias) {
    return $AgentConversationsTable(attachedDatabase, alias);
  }
}

class AgentConversationRow extends DataClass
    implements Insertable<AgentConversationRow> {
  final String id;
  final String agentId;
  final String title;
  final String channel;
  final String? peerAgentId;
  final int updatedAt;
  const AgentConversationRow({
    required this.id,
    required this.agentId,
    required this.title,
    required this.channel,
    this.peerAgentId,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['agent_id'] = Variable<String>(agentId);
    map['title'] = Variable<String>(title);
    map['channel'] = Variable<String>(channel);
    if (!nullToAbsent || peerAgentId != null) {
      map['peer_agent_id'] = Variable<String>(peerAgentId);
    }
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  AgentConversationsCompanion toCompanion(bool nullToAbsent) {
    return AgentConversationsCompanion(
      id: Value(id),
      agentId: Value(agentId),
      title: Value(title),
      channel: Value(channel),
      peerAgentId: peerAgentId == null && nullToAbsent
          ? const Value.absent()
          : Value(peerAgentId),
      updatedAt: Value(updatedAt),
    );
  }

  factory AgentConversationRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AgentConversationRow(
      id: serializer.fromJson<String>(json['id']),
      agentId: serializer.fromJson<String>(json['agentId']),
      title: serializer.fromJson<String>(json['title']),
      channel: serializer.fromJson<String>(json['channel']),
      peerAgentId: serializer.fromJson<String?>(json['peerAgentId']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'agentId': serializer.toJson<String>(agentId),
      'title': serializer.toJson<String>(title),
      'channel': serializer.toJson<String>(channel),
      'peerAgentId': serializer.toJson<String?>(peerAgentId),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  AgentConversationRow copyWith({
    String? id,
    String? agentId,
    String? title,
    String? channel,
    Value<String?> peerAgentId = const Value.absent(),
    int? updatedAt,
  }) => AgentConversationRow(
    id: id ?? this.id,
    agentId: agentId ?? this.agentId,
    title: title ?? this.title,
    channel: channel ?? this.channel,
    peerAgentId: peerAgentId.present ? peerAgentId.value : this.peerAgentId,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  AgentConversationRow copyWithCompanion(AgentConversationsCompanion data) {
    return AgentConversationRow(
      id: data.id.present ? data.id.value : this.id,
      agentId: data.agentId.present ? data.agentId.value : this.agentId,
      title: data.title.present ? data.title.value : this.title,
      channel: data.channel.present ? data.channel.value : this.channel,
      peerAgentId: data.peerAgentId.present
          ? data.peerAgentId.value
          : this.peerAgentId,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AgentConversationRow(')
          ..write('id: $id, ')
          ..write('agentId: $agentId, ')
          ..write('title: $title, ')
          ..write('channel: $channel, ')
          ..write('peerAgentId: $peerAgentId, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, agentId, title, channel, peerAgentId, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentConversationRow &&
          other.id == this.id &&
          other.agentId == this.agentId &&
          other.title == this.title &&
          other.channel == this.channel &&
          other.peerAgentId == this.peerAgentId &&
          other.updatedAt == this.updatedAt);
}

class AgentConversationsCompanion
    extends UpdateCompanion<AgentConversationRow> {
  final Value<String> id;
  final Value<String> agentId;
  final Value<String> title;
  final Value<String> channel;
  final Value<String?> peerAgentId;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const AgentConversationsCompanion({
    this.id = const Value.absent(),
    this.agentId = const Value.absent(),
    this.title = const Value.absent(),
    this.channel = const Value.absent(),
    this.peerAgentId = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentConversationsCompanion.insert({
    required String id,
    required String agentId,
    required String title,
    this.channel = const Value.absent(),
    this.peerAgentId = const Value.absent(),
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       agentId = Value(agentId),
       title = Value(title),
       updatedAt = Value(updatedAt);
  static Insertable<AgentConversationRow> custom({
    Expression<String>? id,
    Expression<String>? agentId,
    Expression<String>? title,
    Expression<String>? channel,
    Expression<String>? peerAgentId,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (agentId != null) 'agent_id': agentId,
      if (title != null) 'title': title,
      if (channel != null) 'channel': channel,
      if (peerAgentId != null) 'peer_agent_id': peerAgentId,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AgentConversationsCompanion copyWith({
    Value<String>? id,
    Value<String>? agentId,
    Value<String>? title,
    Value<String>? channel,
    Value<String?>? peerAgentId,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return AgentConversationsCompanion(
      id: id ?? this.id,
      agentId: agentId ?? this.agentId,
      title: title ?? this.title,
      channel: channel ?? this.channel,
      peerAgentId: peerAgentId ?? this.peerAgentId,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (agentId.present) {
      map['agent_id'] = Variable<String>(agentId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (channel.present) {
      map['channel'] = Variable<String>(channel.value);
    }
    if (peerAgentId.present) {
      map['peer_agent_id'] = Variable<String>(peerAgentId.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AgentConversationsCompanion(')
          ..write('id: $id, ')
          ..write('agentId: $agentId, ')
          ..write('title: $title, ')
          ..write('channel: $channel, ')
          ..write('peerAgentId: $peerAgentId, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AgentMessagesTable extends AgentMessages
    with TableInfo<$AgentMessagesTable, AgentMessageRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AgentMessagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _conversationIdMeta = const VerificationMeta(
    'conversationId',
  );
  @override
  late final GeneratedColumn<String> conversationId = GeneratedColumn<String>(
    'conversation_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _roleMeta = const VerificationMeta('role');
  @override
  late final GeneratedColumn<String> role = GeneratedColumn<String>(
    'role',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentMeta = const VerificationMeta(
    'content',
  );
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
    'content',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modelRefMeta = const VerificationMeta(
    'modelRef',
  );
  @override
  late final GeneratedColumn<String> modelRef = GeneratedColumn<String>(
    'model_ref',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    conversationId,
    role,
    content,
    modelRef,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'agent_messages';
  @override
  VerificationContext validateIntegrity(
    Insertable<AgentMessageRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('conversation_id')) {
      context.handle(
        _conversationIdMeta,
        conversationId.isAcceptableOrUnknown(
          data['conversation_id']!,
          _conversationIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_conversationIdMeta);
    }
    if (data.containsKey('role')) {
      context.handle(
        _roleMeta,
        role.isAcceptableOrUnknown(data['role']!, _roleMeta),
      );
    } else if (isInserting) {
      context.missing(_roleMeta);
    }
    if (data.containsKey('content')) {
      context.handle(
        _contentMeta,
        content.isAcceptableOrUnknown(data['content']!, _contentMeta),
      );
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    if (data.containsKey('model_ref')) {
      context.handle(
        _modelRefMeta,
        modelRef.isAcceptableOrUnknown(data['model_ref']!, _modelRefMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AgentMessageRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AgentMessageRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      conversationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}conversation_id'],
      )!,
      role: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}role'],
      )!,
      content: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content'],
      )!,
      modelRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model_ref'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $AgentMessagesTable createAlias(String alias) {
    return $AgentMessagesTable(attachedDatabase, alias);
  }
}

class AgentMessageRow extends DataClass implements Insertable<AgentMessageRow> {
  final String id;
  final String conversationId;
  final String role;
  final String content;
  final String? modelRef;
  final int createdAt;
  const AgentMessageRow({
    required this.id,
    required this.conversationId,
    required this.role,
    required this.content,
    this.modelRef,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['conversation_id'] = Variable<String>(conversationId);
    map['role'] = Variable<String>(role);
    map['content'] = Variable<String>(content);
    if (!nullToAbsent || modelRef != null) {
      map['model_ref'] = Variable<String>(modelRef);
    }
    map['created_at'] = Variable<int>(createdAt);
    return map;
  }

  AgentMessagesCompanion toCompanion(bool nullToAbsent) {
    return AgentMessagesCompanion(
      id: Value(id),
      conversationId: Value(conversationId),
      role: Value(role),
      content: Value(content),
      modelRef: modelRef == null && nullToAbsent
          ? const Value.absent()
          : Value(modelRef),
      createdAt: Value(createdAt),
    );
  }

  factory AgentMessageRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AgentMessageRow(
      id: serializer.fromJson<String>(json['id']),
      conversationId: serializer.fromJson<String>(json['conversationId']),
      role: serializer.fromJson<String>(json['role']),
      content: serializer.fromJson<String>(json['content']),
      modelRef: serializer.fromJson<String?>(json['modelRef']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'conversationId': serializer.toJson<String>(conversationId),
      'role': serializer.toJson<String>(role),
      'content': serializer.toJson<String>(content),
      'modelRef': serializer.toJson<String?>(modelRef),
      'createdAt': serializer.toJson<int>(createdAt),
    };
  }

  AgentMessageRow copyWith({
    String? id,
    String? conversationId,
    String? role,
    String? content,
    Value<String?> modelRef = const Value.absent(),
    int? createdAt,
  }) => AgentMessageRow(
    id: id ?? this.id,
    conversationId: conversationId ?? this.conversationId,
    role: role ?? this.role,
    content: content ?? this.content,
    modelRef: modelRef.present ? modelRef.value : this.modelRef,
    createdAt: createdAt ?? this.createdAt,
  );
  AgentMessageRow copyWithCompanion(AgentMessagesCompanion data) {
    return AgentMessageRow(
      id: data.id.present ? data.id.value : this.id,
      conversationId: data.conversationId.present
          ? data.conversationId.value
          : this.conversationId,
      role: data.role.present ? data.role.value : this.role,
      content: data.content.present ? data.content.value : this.content,
      modelRef: data.modelRef.present ? data.modelRef.value : this.modelRef,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AgentMessageRow(')
          ..write('id: $id, ')
          ..write('conversationId: $conversationId, ')
          ..write('role: $role, ')
          ..write('content: $content, ')
          ..write('modelRef: $modelRef, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, conversationId, role, content, modelRef, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentMessageRow &&
          other.id == this.id &&
          other.conversationId == this.conversationId &&
          other.role == this.role &&
          other.content == this.content &&
          other.modelRef == this.modelRef &&
          other.createdAt == this.createdAt);
}

class AgentMessagesCompanion extends UpdateCompanion<AgentMessageRow> {
  final Value<String> id;
  final Value<String> conversationId;
  final Value<String> role;
  final Value<String> content;
  final Value<String?> modelRef;
  final Value<int> createdAt;
  final Value<int> rowid;
  const AgentMessagesCompanion({
    this.id = const Value.absent(),
    this.conversationId = const Value.absent(),
    this.role = const Value.absent(),
    this.content = const Value.absent(),
    this.modelRef = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentMessagesCompanion.insert({
    required String id,
    required String conversationId,
    required String role,
    required String content,
    this.modelRef = const Value.absent(),
    required int createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       conversationId = Value(conversationId),
       role = Value(role),
       content = Value(content),
       createdAt = Value(createdAt);
  static Insertable<AgentMessageRow> custom({
    Expression<String>? id,
    Expression<String>? conversationId,
    Expression<String>? role,
    Expression<String>? content,
    Expression<String>? modelRef,
    Expression<int>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (conversationId != null) 'conversation_id': conversationId,
      if (role != null) 'role': role,
      if (content != null) 'content': content,
      if (modelRef != null) 'model_ref': modelRef,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AgentMessagesCompanion copyWith({
    Value<String>? id,
    Value<String>? conversationId,
    Value<String>? role,
    Value<String>? content,
    Value<String?>? modelRef,
    Value<int>? createdAt,
    Value<int>? rowid,
  }) {
    return AgentMessagesCompanion(
      id: id ?? this.id,
      conversationId: conversationId ?? this.conversationId,
      role: role ?? this.role,
      content: content ?? this.content,
      modelRef: modelRef ?? this.modelRef,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (conversationId.present) {
      map['conversation_id'] = Variable<String>(conversationId.value);
    }
    if (role.present) {
      map['role'] = Variable<String>(role.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (modelRef.present) {
      map['model_ref'] = Variable<String>(modelRef.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AgentMessagesCompanion(')
          ..write('id: $id, ')
          ..write('conversationId: $conversationId, ')
          ..write('role: $role, ')
          ..write('content: $content, ')
          ..write('modelRef: $modelRef, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AgentSkillsTable extends AgentSkills
    with TableInfo<$AgentSkillsTable, AgentSkillRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AgentSkillsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _agentIdMeta = const VerificationMeta(
    'agentId',
  );
  @override
  late final GeneratedColumn<String> agentId = GeneratedColumn<String>(
    'agent_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _enabledMeta = const VerificationMeta(
    'enabled',
  );
  @override
  late final GeneratedColumn<bool> enabled = GeneratedColumn<bool>(
    'enabled',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("enabled" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _instructionsMeta = const VerificationMeta(
    'instructions',
  );
  @override
  late final GeneratedColumn<String> instructions = GeneratedColumn<String>(
    'instructions',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  @override
  late final GeneratedColumn<String> version = GeneratedColumn<String>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('1.0.0'),
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('Local'),
  );
  static const VerificationMeta _filesJsonMeta = const VerificationMeta(
    'filesJson',
  );
  @override
  late final GeneratedColumn<String> filesJson = GeneratedColumn<String>(
    'files_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    agentId,
    name,
    description,
    enabled,
    instructions,
    version,
    source,
    filesJson,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'agent_skills';
  @override
  VerificationContext validateIntegrity(
    Insertable<AgentSkillRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('agent_id')) {
      context.handle(
        _agentIdMeta,
        agentId.isAcceptableOrUnknown(data['agent_id']!, _agentIdMeta),
      );
    } else if (isInserting) {
      context.missing(_agentIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_descriptionMeta);
    }
    if (data.containsKey('enabled')) {
      context.handle(
        _enabledMeta,
        enabled.isAcceptableOrUnknown(data['enabled']!, _enabledMeta),
      );
    }
    if (data.containsKey('instructions')) {
      context.handle(
        _instructionsMeta,
        instructions.isAcceptableOrUnknown(
          data['instructions']!,
          _instructionsMeta,
        ),
      );
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    }
    if (data.containsKey('files_json')) {
      context.handle(
        _filesJsonMeta,
        filesJson.isAcceptableOrUnknown(data['files_json']!, _filesJsonMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AgentSkillRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AgentSkillRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      agentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}agent_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      )!,
      enabled: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}enabled'],
      )!,
      instructions: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instructions'],
      )!,
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}version'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      filesJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}files_json'],
      )!,
    );
  }

  @override
  $AgentSkillsTable createAlias(String alias) {
    return $AgentSkillsTable(attachedDatabase, alias);
  }
}

class AgentSkillRow extends DataClass implements Insertable<AgentSkillRow> {
  final String id;
  final String agentId;
  final String name;
  final String description;
  final bool enabled;
  final String instructions;
  final String version;
  final String source;
  final String filesJson;
  const AgentSkillRow({
    required this.id,
    required this.agentId,
    required this.name,
    required this.description,
    required this.enabled,
    required this.instructions,
    required this.version,
    required this.source,
    required this.filesJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['agent_id'] = Variable<String>(agentId);
    map['name'] = Variable<String>(name);
    map['description'] = Variable<String>(description);
    map['enabled'] = Variable<bool>(enabled);
    map['instructions'] = Variable<String>(instructions);
    map['version'] = Variable<String>(version);
    map['source'] = Variable<String>(source);
    map['files_json'] = Variable<String>(filesJson);
    return map;
  }

  AgentSkillsCompanion toCompanion(bool nullToAbsent) {
    return AgentSkillsCompanion(
      id: Value(id),
      agentId: Value(agentId),
      name: Value(name),
      description: Value(description),
      enabled: Value(enabled),
      instructions: Value(instructions),
      version: Value(version),
      source: Value(source),
      filesJson: Value(filesJson),
    );
  }

  factory AgentSkillRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AgentSkillRow(
      id: serializer.fromJson<String>(json['id']),
      agentId: serializer.fromJson<String>(json['agentId']),
      name: serializer.fromJson<String>(json['name']),
      description: serializer.fromJson<String>(json['description']),
      enabled: serializer.fromJson<bool>(json['enabled']),
      instructions: serializer.fromJson<String>(json['instructions']),
      version: serializer.fromJson<String>(json['version']),
      source: serializer.fromJson<String>(json['source']),
      filesJson: serializer.fromJson<String>(json['filesJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'agentId': serializer.toJson<String>(agentId),
      'name': serializer.toJson<String>(name),
      'description': serializer.toJson<String>(description),
      'enabled': serializer.toJson<bool>(enabled),
      'instructions': serializer.toJson<String>(instructions),
      'version': serializer.toJson<String>(version),
      'source': serializer.toJson<String>(source),
      'filesJson': serializer.toJson<String>(filesJson),
    };
  }

  AgentSkillRow copyWith({
    String? id,
    String? agentId,
    String? name,
    String? description,
    bool? enabled,
    String? instructions,
    String? version,
    String? source,
    String? filesJson,
  }) => AgentSkillRow(
    id: id ?? this.id,
    agentId: agentId ?? this.agentId,
    name: name ?? this.name,
    description: description ?? this.description,
    enabled: enabled ?? this.enabled,
    instructions: instructions ?? this.instructions,
    version: version ?? this.version,
    source: source ?? this.source,
    filesJson: filesJson ?? this.filesJson,
  );
  AgentSkillRow copyWithCompanion(AgentSkillsCompanion data) {
    return AgentSkillRow(
      id: data.id.present ? data.id.value : this.id,
      agentId: data.agentId.present ? data.agentId.value : this.agentId,
      name: data.name.present ? data.name.value : this.name,
      description: data.description.present
          ? data.description.value
          : this.description,
      enabled: data.enabled.present ? data.enabled.value : this.enabled,
      instructions: data.instructions.present
          ? data.instructions.value
          : this.instructions,
      version: data.version.present ? data.version.value : this.version,
      source: data.source.present ? data.source.value : this.source,
      filesJson: data.filesJson.present ? data.filesJson.value : this.filesJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AgentSkillRow(')
          ..write('id: $id, ')
          ..write('agentId: $agentId, ')
          ..write('name: $name, ')
          ..write('description: $description, ')
          ..write('enabled: $enabled, ')
          ..write('instructions: $instructions, ')
          ..write('version: $version, ')
          ..write('source: $source, ')
          ..write('filesJson: $filesJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    agentId,
    name,
    description,
    enabled,
    instructions,
    version,
    source,
    filesJson,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentSkillRow &&
          other.id == this.id &&
          other.agentId == this.agentId &&
          other.name == this.name &&
          other.description == this.description &&
          other.enabled == this.enabled &&
          other.instructions == this.instructions &&
          other.version == this.version &&
          other.source == this.source &&
          other.filesJson == this.filesJson);
}

class AgentSkillsCompanion extends UpdateCompanion<AgentSkillRow> {
  final Value<String> id;
  final Value<String> agentId;
  final Value<String> name;
  final Value<String> description;
  final Value<bool> enabled;
  final Value<String> instructions;
  final Value<String> version;
  final Value<String> source;
  final Value<String> filesJson;
  final Value<int> rowid;
  const AgentSkillsCompanion({
    this.id = const Value.absent(),
    this.agentId = const Value.absent(),
    this.name = const Value.absent(),
    this.description = const Value.absent(),
    this.enabled = const Value.absent(),
    this.instructions = const Value.absent(),
    this.version = const Value.absent(),
    this.source = const Value.absent(),
    this.filesJson = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentSkillsCompanion.insert({
    required String id,
    required String agentId,
    required String name,
    required String description,
    this.enabled = const Value.absent(),
    this.instructions = const Value.absent(),
    this.version = const Value.absent(),
    this.source = const Value.absent(),
    this.filesJson = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       agentId = Value(agentId),
       name = Value(name),
       description = Value(description);
  static Insertable<AgentSkillRow> custom({
    Expression<String>? id,
    Expression<String>? agentId,
    Expression<String>? name,
    Expression<String>? description,
    Expression<bool>? enabled,
    Expression<String>? instructions,
    Expression<String>? version,
    Expression<String>? source,
    Expression<String>? filesJson,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (agentId != null) 'agent_id': agentId,
      if (name != null) 'name': name,
      if (description != null) 'description': description,
      if (enabled != null) 'enabled': enabled,
      if (instructions != null) 'instructions': instructions,
      if (version != null) 'version': version,
      if (source != null) 'source': source,
      if (filesJson != null) 'files_json': filesJson,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AgentSkillsCompanion copyWith({
    Value<String>? id,
    Value<String>? agentId,
    Value<String>? name,
    Value<String>? description,
    Value<bool>? enabled,
    Value<String>? instructions,
    Value<String>? version,
    Value<String>? source,
    Value<String>? filesJson,
    Value<int>? rowid,
  }) {
    return AgentSkillsCompanion(
      id: id ?? this.id,
      agentId: agentId ?? this.agentId,
      name: name ?? this.name,
      description: description ?? this.description,
      enabled: enabled ?? this.enabled,
      instructions: instructions ?? this.instructions,
      version: version ?? this.version,
      source: source ?? this.source,
      filesJson: filesJson ?? this.filesJson,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (agentId.present) {
      map['agent_id'] = Variable<String>(agentId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (enabled.present) {
      map['enabled'] = Variable<bool>(enabled.value);
    }
    if (instructions.present) {
      map['instructions'] = Variable<String>(instructions.value);
    }
    if (version.present) {
      map['version'] = Variable<String>(version.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (filesJson.present) {
      map['files_json'] = Variable<String>(filesJson.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AgentSkillsCompanion(')
          ..write('id: $id, ')
          ..write('agentId: $agentId, ')
          ..write('name: $name, ')
          ..write('description: $description, ')
          ..write('enabled: $enabled, ')
          ..write('instructions: $instructions, ')
          ..write('version: $version, ')
          ..write('source: $source, ')
          ..write('filesJson: $filesJson, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AgentToolsTable extends AgentTools
    with TableInfo<$AgentToolsTable, AgentToolRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AgentToolsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _agentIdMeta = const VerificationMeta(
    'agentId',
  );
  @override
  late final GeneratedColumn<String> agentId = GeneratedColumn<String>(
    'agent_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _enabledMeta = const VerificationMeta(
    'enabled',
  );
  @override
  late final GeneratedColumn<bool> enabled = GeneratedColumn<bool>(
    'enabled',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("enabled" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _permissionLevelMeta = const VerificationMeta(
    'permissionLevel',
  );
  @override
  late final GeneratedColumn<String> permissionLevel = GeneratedColumn<String>(
    'permission_level',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('Standard'),
  );
  static const VerificationMeta _inputSchemaJsonMeta = const VerificationMeta(
    'inputSchemaJson',
  );
  @override
  late final GeneratedColumn<String> inputSchemaJson = GeneratedColumn<String>(
    'input_schema_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{"type":"object","properties":{}}'),
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('Builtin'),
  );
  static const VerificationMeta _configJsonMeta = const VerificationMeta(
    'configJson',
  );
  @override
  late final GeneratedColumn<String> configJson = GeneratedColumn<String>(
    'config_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _lastResultMeta = const VerificationMeta(
    'lastResult',
  );
  @override
  late final GeneratedColumn<String> lastResult = GeneratedColumn<String>(
    'last_result',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    agentId,
    name,
    description,
    enabled,
    permissionLevel,
    inputSchemaJson,
    source,
    configJson,
    lastResult,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'agent_tools';
  @override
  VerificationContext validateIntegrity(
    Insertable<AgentToolRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('agent_id')) {
      context.handle(
        _agentIdMeta,
        agentId.isAcceptableOrUnknown(data['agent_id']!, _agentIdMeta),
      );
    } else if (isInserting) {
      context.missing(_agentIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_descriptionMeta);
    }
    if (data.containsKey('enabled')) {
      context.handle(
        _enabledMeta,
        enabled.isAcceptableOrUnknown(data['enabled']!, _enabledMeta),
      );
    }
    if (data.containsKey('permission_level')) {
      context.handle(
        _permissionLevelMeta,
        permissionLevel.isAcceptableOrUnknown(
          data['permission_level']!,
          _permissionLevelMeta,
        ),
      );
    }
    if (data.containsKey('input_schema_json')) {
      context.handle(
        _inputSchemaJsonMeta,
        inputSchemaJson.isAcceptableOrUnknown(
          data['input_schema_json']!,
          _inputSchemaJsonMeta,
        ),
      );
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    }
    if (data.containsKey('config_json')) {
      context.handle(
        _configJsonMeta,
        configJson.isAcceptableOrUnknown(data['config_json']!, _configJsonMeta),
      );
    }
    if (data.containsKey('last_result')) {
      context.handle(
        _lastResultMeta,
        lastResult.isAcceptableOrUnknown(data['last_result']!, _lastResultMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AgentToolRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AgentToolRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      agentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}agent_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      )!,
      enabled: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}enabled'],
      )!,
      permissionLevel: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}permission_level'],
      )!,
      inputSchemaJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}input_schema_json'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      configJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}config_json'],
      )!,
      lastResult: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_result'],
      ),
    );
  }

  @override
  $AgentToolsTable createAlias(String alias) {
    return $AgentToolsTable(attachedDatabase, alias);
  }
}

class AgentToolRow extends DataClass implements Insertable<AgentToolRow> {
  final String id;
  final String agentId;
  final String name;
  final String description;
  final bool enabled;
  final String permissionLevel;
  final String inputSchemaJson;
  final String source;
  final String configJson;
  final String? lastResult;
  const AgentToolRow({
    required this.id,
    required this.agentId,
    required this.name,
    required this.description,
    required this.enabled,
    required this.permissionLevel,
    required this.inputSchemaJson,
    required this.source,
    required this.configJson,
    this.lastResult,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['agent_id'] = Variable<String>(agentId);
    map['name'] = Variable<String>(name);
    map['description'] = Variable<String>(description);
    map['enabled'] = Variable<bool>(enabled);
    map['permission_level'] = Variable<String>(permissionLevel);
    map['input_schema_json'] = Variable<String>(inputSchemaJson);
    map['source'] = Variable<String>(source);
    map['config_json'] = Variable<String>(configJson);
    if (!nullToAbsent || lastResult != null) {
      map['last_result'] = Variable<String>(lastResult);
    }
    return map;
  }

  AgentToolsCompanion toCompanion(bool nullToAbsent) {
    return AgentToolsCompanion(
      id: Value(id),
      agentId: Value(agentId),
      name: Value(name),
      description: Value(description),
      enabled: Value(enabled),
      permissionLevel: Value(permissionLevel),
      inputSchemaJson: Value(inputSchemaJson),
      source: Value(source),
      configJson: Value(configJson),
      lastResult: lastResult == null && nullToAbsent
          ? const Value.absent()
          : Value(lastResult),
    );
  }

  factory AgentToolRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AgentToolRow(
      id: serializer.fromJson<String>(json['id']),
      agentId: serializer.fromJson<String>(json['agentId']),
      name: serializer.fromJson<String>(json['name']),
      description: serializer.fromJson<String>(json['description']),
      enabled: serializer.fromJson<bool>(json['enabled']),
      permissionLevel: serializer.fromJson<String>(json['permissionLevel']),
      inputSchemaJson: serializer.fromJson<String>(json['inputSchemaJson']),
      source: serializer.fromJson<String>(json['source']),
      configJson: serializer.fromJson<String>(json['configJson']),
      lastResult: serializer.fromJson<String?>(json['lastResult']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'agentId': serializer.toJson<String>(agentId),
      'name': serializer.toJson<String>(name),
      'description': serializer.toJson<String>(description),
      'enabled': serializer.toJson<bool>(enabled),
      'permissionLevel': serializer.toJson<String>(permissionLevel),
      'inputSchemaJson': serializer.toJson<String>(inputSchemaJson),
      'source': serializer.toJson<String>(source),
      'configJson': serializer.toJson<String>(configJson),
      'lastResult': serializer.toJson<String?>(lastResult),
    };
  }

  AgentToolRow copyWith({
    String? id,
    String? agentId,
    String? name,
    String? description,
    bool? enabled,
    String? permissionLevel,
    String? inputSchemaJson,
    String? source,
    String? configJson,
    Value<String?> lastResult = const Value.absent(),
  }) => AgentToolRow(
    id: id ?? this.id,
    agentId: agentId ?? this.agentId,
    name: name ?? this.name,
    description: description ?? this.description,
    enabled: enabled ?? this.enabled,
    permissionLevel: permissionLevel ?? this.permissionLevel,
    inputSchemaJson: inputSchemaJson ?? this.inputSchemaJson,
    source: source ?? this.source,
    configJson: configJson ?? this.configJson,
    lastResult: lastResult.present ? lastResult.value : this.lastResult,
  );
  AgentToolRow copyWithCompanion(AgentToolsCompanion data) {
    return AgentToolRow(
      id: data.id.present ? data.id.value : this.id,
      agentId: data.agentId.present ? data.agentId.value : this.agentId,
      name: data.name.present ? data.name.value : this.name,
      description: data.description.present
          ? data.description.value
          : this.description,
      enabled: data.enabled.present ? data.enabled.value : this.enabled,
      permissionLevel: data.permissionLevel.present
          ? data.permissionLevel.value
          : this.permissionLevel,
      inputSchemaJson: data.inputSchemaJson.present
          ? data.inputSchemaJson.value
          : this.inputSchemaJson,
      source: data.source.present ? data.source.value : this.source,
      configJson: data.configJson.present
          ? data.configJson.value
          : this.configJson,
      lastResult: data.lastResult.present
          ? data.lastResult.value
          : this.lastResult,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AgentToolRow(')
          ..write('id: $id, ')
          ..write('agentId: $agentId, ')
          ..write('name: $name, ')
          ..write('description: $description, ')
          ..write('enabled: $enabled, ')
          ..write('permissionLevel: $permissionLevel, ')
          ..write('inputSchemaJson: $inputSchemaJson, ')
          ..write('source: $source, ')
          ..write('configJson: $configJson, ')
          ..write('lastResult: $lastResult')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    agentId,
    name,
    description,
    enabled,
    permissionLevel,
    inputSchemaJson,
    source,
    configJson,
    lastResult,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentToolRow &&
          other.id == this.id &&
          other.agentId == this.agentId &&
          other.name == this.name &&
          other.description == this.description &&
          other.enabled == this.enabled &&
          other.permissionLevel == this.permissionLevel &&
          other.inputSchemaJson == this.inputSchemaJson &&
          other.source == this.source &&
          other.configJson == this.configJson &&
          other.lastResult == this.lastResult);
}

class AgentToolsCompanion extends UpdateCompanion<AgentToolRow> {
  final Value<String> id;
  final Value<String> agentId;
  final Value<String> name;
  final Value<String> description;
  final Value<bool> enabled;
  final Value<String> permissionLevel;
  final Value<String> inputSchemaJson;
  final Value<String> source;
  final Value<String> configJson;
  final Value<String?> lastResult;
  final Value<int> rowid;
  const AgentToolsCompanion({
    this.id = const Value.absent(),
    this.agentId = const Value.absent(),
    this.name = const Value.absent(),
    this.description = const Value.absent(),
    this.enabled = const Value.absent(),
    this.permissionLevel = const Value.absent(),
    this.inputSchemaJson = const Value.absent(),
    this.source = const Value.absent(),
    this.configJson = const Value.absent(),
    this.lastResult = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentToolsCompanion.insert({
    required String id,
    required String agentId,
    required String name,
    required String description,
    this.enabled = const Value.absent(),
    this.permissionLevel = const Value.absent(),
    this.inputSchemaJson = const Value.absent(),
    this.source = const Value.absent(),
    this.configJson = const Value.absent(),
    this.lastResult = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       agentId = Value(agentId),
       name = Value(name),
       description = Value(description);
  static Insertable<AgentToolRow> custom({
    Expression<String>? id,
    Expression<String>? agentId,
    Expression<String>? name,
    Expression<String>? description,
    Expression<bool>? enabled,
    Expression<String>? permissionLevel,
    Expression<String>? inputSchemaJson,
    Expression<String>? source,
    Expression<String>? configJson,
    Expression<String>? lastResult,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (agentId != null) 'agent_id': agentId,
      if (name != null) 'name': name,
      if (description != null) 'description': description,
      if (enabled != null) 'enabled': enabled,
      if (permissionLevel != null) 'permission_level': permissionLevel,
      if (inputSchemaJson != null) 'input_schema_json': inputSchemaJson,
      if (source != null) 'source': source,
      if (configJson != null) 'config_json': configJson,
      if (lastResult != null) 'last_result': lastResult,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AgentToolsCompanion copyWith({
    Value<String>? id,
    Value<String>? agentId,
    Value<String>? name,
    Value<String>? description,
    Value<bool>? enabled,
    Value<String>? permissionLevel,
    Value<String>? inputSchemaJson,
    Value<String>? source,
    Value<String>? configJson,
    Value<String?>? lastResult,
    Value<int>? rowid,
  }) {
    return AgentToolsCompanion(
      id: id ?? this.id,
      agentId: agentId ?? this.agentId,
      name: name ?? this.name,
      description: description ?? this.description,
      enabled: enabled ?? this.enabled,
      permissionLevel: permissionLevel ?? this.permissionLevel,
      inputSchemaJson: inputSchemaJson ?? this.inputSchemaJson,
      source: source ?? this.source,
      configJson: configJson ?? this.configJson,
      lastResult: lastResult ?? this.lastResult,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (agentId.present) {
      map['agent_id'] = Variable<String>(agentId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (enabled.present) {
      map['enabled'] = Variable<bool>(enabled.value);
    }
    if (permissionLevel.present) {
      map['permission_level'] = Variable<String>(permissionLevel.value);
    }
    if (inputSchemaJson.present) {
      map['input_schema_json'] = Variable<String>(inputSchemaJson.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (configJson.present) {
      map['config_json'] = Variable<String>(configJson.value);
    }
    if (lastResult.present) {
      map['last_result'] = Variable<String>(lastResult.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AgentToolsCompanion(')
          ..write('id: $id, ')
          ..write('agentId: $agentId, ')
          ..write('name: $name, ')
          ..write('description: $description, ')
          ..write('enabled: $enabled, ')
          ..write('permissionLevel: $permissionLevel, ')
          ..write('inputSchemaJson: $inputSchemaJson, ')
          ..write('source: $source, ')
          ..write('configJson: $configJson, ')
          ..write('lastResult: $lastResult, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AgentMcpServersTable extends AgentMcpServers
    with TableInfo<$AgentMcpServersTable, AgentMcpServerRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AgentMcpServersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _agentIdMeta = const VerificationMeta(
    'agentId',
  );
  @override
  late final GeneratedColumn<String> agentId = GeneratedColumn<String>(
    'agent_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endpointMeta = const VerificationMeta(
    'endpoint',
  );
  @override
  late final GeneratedColumn<String> endpoint = GeneratedColumn<String>(
    'endpoint',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('Disconnected'),
  );
  static const VerificationMeta _toolsSummaryMeta = const VerificationMeta(
    'toolsSummary',
  );
  @override
  late final GeneratedColumn<String> toolsSummary = GeneratedColumn<String>(
    'tools_summary',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _transportMeta = const VerificationMeta(
    'transport',
  );
  @override
  late final GeneratedColumn<String> transport = GeneratedColumn<String>(
    'transport',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('streamable_http'),
  );
  static const VerificationMeta _argsJsonMeta = const VerificationMeta(
    'argsJson',
  );
  @override
  late final GeneratedColumn<String> argsJson = GeneratedColumn<String>(
    'args_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _envJsonMeta = const VerificationMeta(
    'envJson',
  );
  @override
  late final GeneratedColumn<String> envJson = GeneratedColumn<String>(
    'env_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _authHeaderMeta = const VerificationMeta(
    'authHeader',
  );
  @override
  late final GeneratedColumn<String> authHeader = GeneratedColumn<String>(
    'auth_header',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _enabledMeta = const VerificationMeta(
    'enabled',
  );
  @override
  late final GeneratedColumn<bool> enabled = GeneratedColumn<bool>(
    'enabled',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("enabled" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _discoveredToolsJsonMeta =
      const VerificationMeta('discoveredToolsJson');
  @override
  late final GeneratedColumn<String> discoveredToolsJson =
      GeneratedColumn<String>(
        'discovered_tools_json',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('[]'),
      );
  static const VerificationMeta _discoveredResourcesJsonMeta =
      const VerificationMeta('discoveredResourcesJson');
  @override
  late final GeneratedColumn<String> discoveredResourcesJson =
      GeneratedColumn<String>(
        'discovered_resources_json',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('[]'),
      );
  static const VerificationMeta _discoveredPromptsJsonMeta =
      const VerificationMeta('discoveredPromptsJson');
  @override
  late final GeneratedColumn<String> discoveredPromptsJson =
      GeneratedColumn<String>(
        'discovered_prompts_json',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('[]'),
      );
  static const VerificationMeta _lastErrorMeta = const VerificationMeta(
    'lastError',
  );
  @override
  late final GeneratedColumn<String> lastError = GeneratedColumn<String>(
    'last_error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastCheckedAtMeta = const VerificationMeta(
    'lastCheckedAt',
  );
  @override
  late final GeneratedColumn<int> lastCheckedAt = GeneratedColumn<int>(
    'last_checked_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    agentId,
    name,
    endpoint,
    status,
    toolsSummary,
    description,
    transport,
    argsJson,
    envJson,
    authHeader,
    enabled,
    discoveredToolsJson,
    discoveredResourcesJson,
    discoveredPromptsJson,
    lastError,
    lastCheckedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'agent_mcp_servers';
  @override
  VerificationContext validateIntegrity(
    Insertable<AgentMcpServerRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('agent_id')) {
      context.handle(
        _agentIdMeta,
        agentId.isAcceptableOrUnknown(data['agent_id']!, _agentIdMeta),
      );
    } else if (isInserting) {
      context.missing(_agentIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('endpoint')) {
      context.handle(
        _endpointMeta,
        endpoint.isAcceptableOrUnknown(data['endpoint']!, _endpointMeta),
      );
    } else if (isInserting) {
      context.missing(_endpointMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('tools_summary')) {
      context.handle(
        _toolsSummaryMeta,
        toolsSummary.isAcceptableOrUnknown(
          data['tools_summary']!,
          _toolsSummaryMeta,
        ),
      );
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    if (data.containsKey('transport')) {
      context.handle(
        _transportMeta,
        transport.isAcceptableOrUnknown(data['transport']!, _transportMeta),
      );
    }
    if (data.containsKey('args_json')) {
      context.handle(
        _argsJsonMeta,
        argsJson.isAcceptableOrUnknown(data['args_json']!, _argsJsonMeta),
      );
    }
    if (data.containsKey('env_json')) {
      context.handle(
        _envJsonMeta,
        envJson.isAcceptableOrUnknown(data['env_json']!, _envJsonMeta),
      );
    }
    if (data.containsKey('auth_header')) {
      context.handle(
        _authHeaderMeta,
        authHeader.isAcceptableOrUnknown(data['auth_header']!, _authHeaderMeta),
      );
    }
    if (data.containsKey('enabled')) {
      context.handle(
        _enabledMeta,
        enabled.isAcceptableOrUnknown(data['enabled']!, _enabledMeta),
      );
    }
    if (data.containsKey('discovered_tools_json')) {
      context.handle(
        _discoveredToolsJsonMeta,
        discoveredToolsJson.isAcceptableOrUnknown(
          data['discovered_tools_json']!,
          _discoveredToolsJsonMeta,
        ),
      );
    }
    if (data.containsKey('discovered_resources_json')) {
      context.handle(
        _discoveredResourcesJsonMeta,
        discoveredResourcesJson.isAcceptableOrUnknown(
          data['discovered_resources_json']!,
          _discoveredResourcesJsonMeta,
        ),
      );
    }
    if (data.containsKey('discovered_prompts_json')) {
      context.handle(
        _discoveredPromptsJsonMeta,
        discoveredPromptsJson.isAcceptableOrUnknown(
          data['discovered_prompts_json']!,
          _discoveredPromptsJsonMeta,
        ),
      );
    }
    if (data.containsKey('last_error')) {
      context.handle(
        _lastErrorMeta,
        lastError.isAcceptableOrUnknown(data['last_error']!, _lastErrorMeta),
      );
    }
    if (data.containsKey('last_checked_at')) {
      context.handle(
        _lastCheckedAtMeta,
        lastCheckedAt.isAcceptableOrUnknown(
          data['last_checked_at']!,
          _lastCheckedAtMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AgentMcpServerRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AgentMcpServerRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      agentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}agent_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      endpoint: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}endpoint'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      toolsSummary: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tools_summary'],
      )!,
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      )!,
      transport: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}transport'],
      )!,
      argsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}args_json'],
      )!,
      envJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}env_json'],
      )!,
      authHeader: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}auth_header'],
      )!,
      enabled: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}enabled'],
      )!,
      discoveredToolsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}discovered_tools_json'],
      )!,
      discoveredResourcesJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}discovered_resources_json'],
      )!,
      discoveredPromptsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}discovered_prompts_json'],
      )!,
      lastError: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_error'],
      ),
      lastCheckedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_checked_at'],
      ),
    );
  }

  @override
  $AgentMcpServersTable createAlias(String alias) {
    return $AgentMcpServersTable(attachedDatabase, alias);
  }
}

class AgentMcpServerRow extends DataClass
    implements Insertable<AgentMcpServerRow> {
  final String id;
  final String agentId;
  final String name;
  final String endpoint;
  final String status;
  final String toolsSummary;
  final String description;
  final String transport;
  final String argsJson;
  final String envJson;
  final String authHeader;
  final bool enabled;
  final String discoveredToolsJson;
  final String discoveredResourcesJson;
  final String discoveredPromptsJson;
  final String? lastError;
  final int? lastCheckedAt;
  const AgentMcpServerRow({
    required this.id,
    required this.agentId,
    required this.name,
    required this.endpoint,
    required this.status,
    required this.toolsSummary,
    required this.description,
    required this.transport,
    required this.argsJson,
    required this.envJson,
    required this.authHeader,
    required this.enabled,
    required this.discoveredToolsJson,
    required this.discoveredResourcesJson,
    required this.discoveredPromptsJson,
    this.lastError,
    this.lastCheckedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['agent_id'] = Variable<String>(agentId);
    map['name'] = Variable<String>(name);
    map['endpoint'] = Variable<String>(endpoint);
    map['status'] = Variable<String>(status);
    map['tools_summary'] = Variable<String>(toolsSummary);
    map['description'] = Variable<String>(description);
    map['transport'] = Variable<String>(transport);
    map['args_json'] = Variable<String>(argsJson);
    map['env_json'] = Variable<String>(envJson);
    map['auth_header'] = Variable<String>(authHeader);
    map['enabled'] = Variable<bool>(enabled);
    map['discovered_tools_json'] = Variable<String>(discoveredToolsJson);
    map['discovered_resources_json'] = Variable<String>(
      discoveredResourcesJson,
    );
    map['discovered_prompts_json'] = Variable<String>(discoveredPromptsJson);
    if (!nullToAbsent || lastError != null) {
      map['last_error'] = Variable<String>(lastError);
    }
    if (!nullToAbsent || lastCheckedAt != null) {
      map['last_checked_at'] = Variable<int>(lastCheckedAt);
    }
    return map;
  }

  AgentMcpServersCompanion toCompanion(bool nullToAbsent) {
    return AgentMcpServersCompanion(
      id: Value(id),
      agentId: Value(agentId),
      name: Value(name),
      endpoint: Value(endpoint),
      status: Value(status),
      toolsSummary: Value(toolsSummary),
      description: Value(description),
      transport: Value(transport),
      argsJson: Value(argsJson),
      envJson: Value(envJson),
      authHeader: Value(authHeader),
      enabled: Value(enabled),
      discoveredToolsJson: Value(discoveredToolsJson),
      discoveredResourcesJson: Value(discoveredResourcesJson),
      discoveredPromptsJson: Value(discoveredPromptsJson),
      lastError: lastError == null && nullToAbsent
          ? const Value.absent()
          : Value(lastError),
      lastCheckedAt: lastCheckedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastCheckedAt),
    );
  }

  factory AgentMcpServerRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AgentMcpServerRow(
      id: serializer.fromJson<String>(json['id']),
      agentId: serializer.fromJson<String>(json['agentId']),
      name: serializer.fromJson<String>(json['name']),
      endpoint: serializer.fromJson<String>(json['endpoint']),
      status: serializer.fromJson<String>(json['status']),
      toolsSummary: serializer.fromJson<String>(json['toolsSummary']),
      description: serializer.fromJson<String>(json['description']),
      transport: serializer.fromJson<String>(json['transport']),
      argsJson: serializer.fromJson<String>(json['argsJson']),
      envJson: serializer.fromJson<String>(json['envJson']),
      authHeader: serializer.fromJson<String>(json['authHeader']),
      enabled: serializer.fromJson<bool>(json['enabled']),
      discoveredToolsJson: serializer.fromJson<String>(
        json['discoveredToolsJson'],
      ),
      discoveredResourcesJson: serializer.fromJson<String>(
        json['discoveredResourcesJson'],
      ),
      discoveredPromptsJson: serializer.fromJson<String>(
        json['discoveredPromptsJson'],
      ),
      lastError: serializer.fromJson<String?>(json['lastError']),
      lastCheckedAt: serializer.fromJson<int?>(json['lastCheckedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'agentId': serializer.toJson<String>(agentId),
      'name': serializer.toJson<String>(name),
      'endpoint': serializer.toJson<String>(endpoint),
      'status': serializer.toJson<String>(status),
      'toolsSummary': serializer.toJson<String>(toolsSummary),
      'description': serializer.toJson<String>(description),
      'transport': serializer.toJson<String>(transport),
      'argsJson': serializer.toJson<String>(argsJson),
      'envJson': serializer.toJson<String>(envJson),
      'authHeader': serializer.toJson<String>(authHeader),
      'enabled': serializer.toJson<bool>(enabled),
      'discoveredToolsJson': serializer.toJson<String>(discoveredToolsJson),
      'discoveredResourcesJson': serializer.toJson<String>(
        discoveredResourcesJson,
      ),
      'discoveredPromptsJson': serializer.toJson<String>(discoveredPromptsJson),
      'lastError': serializer.toJson<String?>(lastError),
      'lastCheckedAt': serializer.toJson<int?>(lastCheckedAt),
    };
  }

  AgentMcpServerRow copyWith({
    String? id,
    String? agentId,
    String? name,
    String? endpoint,
    String? status,
    String? toolsSummary,
    String? description,
    String? transport,
    String? argsJson,
    String? envJson,
    String? authHeader,
    bool? enabled,
    String? discoveredToolsJson,
    String? discoveredResourcesJson,
    String? discoveredPromptsJson,
    Value<String?> lastError = const Value.absent(),
    Value<int?> lastCheckedAt = const Value.absent(),
  }) => AgentMcpServerRow(
    id: id ?? this.id,
    agentId: agentId ?? this.agentId,
    name: name ?? this.name,
    endpoint: endpoint ?? this.endpoint,
    status: status ?? this.status,
    toolsSummary: toolsSummary ?? this.toolsSummary,
    description: description ?? this.description,
    transport: transport ?? this.transport,
    argsJson: argsJson ?? this.argsJson,
    envJson: envJson ?? this.envJson,
    authHeader: authHeader ?? this.authHeader,
    enabled: enabled ?? this.enabled,
    discoveredToolsJson: discoveredToolsJson ?? this.discoveredToolsJson,
    discoveredResourcesJson:
        discoveredResourcesJson ?? this.discoveredResourcesJson,
    discoveredPromptsJson: discoveredPromptsJson ?? this.discoveredPromptsJson,
    lastError: lastError.present ? lastError.value : this.lastError,
    lastCheckedAt: lastCheckedAt.present
        ? lastCheckedAt.value
        : this.lastCheckedAt,
  );
  AgentMcpServerRow copyWithCompanion(AgentMcpServersCompanion data) {
    return AgentMcpServerRow(
      id: data.id.present ? data.id.value : this.id,
      agentId: data.agentId.present ? data.agentId.value : this.agentId,
      name: data.name.present ? data.name.value : this.name,
      endpoint: data.endpoint.present ? data.endpoint.value : this.endpoint,
      status: data.status.present ? data.status.value : this.status,
      toolsSummary: data.toolsSummary.present
          ? data.toolsSummary.value
          : this.toolsSummary,
      description: data.description.present
          ? data.description.value
          : this.description,
      transport: data.transport.present ? data.transport.value : this.transport,
      argsJson: data.argsJson.present ? data.argsJson.value : this.argsJson,
      envJson: data.envJson.present ? data.envJson.value : this.envJson,
      authHeader: data.authHeader.present
          ? data.authHeader.value
          : this.authHeader,
      enabled: data.enabled.present ? data.enabled.value : this.enabled,
      discoveredToolsJson: data.discoveredToolsJson.present
          ? data.discoveredToolsJson.value
          : this.discoveredToolsJson,
      discoveredResourcesJson: data.discoveredResourcesJson.present
          ? data.discoveredResourcesJson.value
          : this.discoveredResourcesJson,
      discoveredPromptsJson: data.discoveredPromptsJson.present
          ? data.discoveredPromptsJson.value
          : this.discoveredPromptsJson,
      lastError: data.lastError.present ? data.lastError.value : this.lastError,
      lastCheckedAt: data.lastCheckedAt.present
          ? data.lastCheckedAt.value
          : this.lastCheckedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AgentMcpServerRow(')
          ..write('id: $id, ')
          ..write('agentId: $agentId, ')
          ..write('name: $name, ')
          ..write('endpoint: $endpoint, ')
          ..write('status: $status, ')
          ..write('toolsSummary: $toolsSummary, ')
          ..write('description: $description, ')
          ..write('transport: $transport, ')
          ..write('argsJson: $argsJson, ')
          ..write('envJson: $envJson, ')
          ..write('authHeader: $authHeader, ')
          ..write('enabled: $enabled, ')
          ..write('discoveredToolsJson: $discoveredToolsJson, ')
          ..write('discoveredResourcesJson: $discoveredResourcesJson, ')
          ..write('discoveredPromptsJson: $discoveredPromptsJson, ')
          ..write('lastError: $lastError, ')
          ..write('lastCheckedAt: $lastCheckedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    agentId,
    name,
    endpoint,
    status,
    toolsSummary,
    description,
    transport,
    argsJson,
    envJson,
    authHeader,
    enabled,
    discoveredToolsJson,
    discoveredResourcesJson,
    discoveredPromptsJson,
    lastError,
    lastCheckedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentMcpServerRow &&
          other.id == this.id &&
          other.agentId == this.agentId &&
          other.name == this.name &&
          other.endpoint == this.endpoint &&
          other.status == this.status &&
          other.toolsSummary == this.toolsSummary &&
          other.description == this.description &&
          other.transport == this.transport &&
          other.argsJson == this.argsJson &&
          other.envJson == this.envJson &&
          other.authHeader == this.authHeader &&
          other.enabled == this.enabled &&
          other.discoveredToolsJson == this.discoveredToolsJson &&
          other.discoveredResourcesJson == this.discoveredResourcesJson &&
          other.discoveredPromptsJson == this.discoveredPromptsJson &&
          other.lastError == this.lastError &&
          other.lastCheckedAt == this.lastCheckedAt);
}

class AgentMcpServersCompanion extends UpdateCompanion<AgentMcpServerRow> {
  final Value<String> id;
  final Value<String> agentId;
  final Value<String> name;
  final Value<String> endpoint;
  final Value<String> status;
  final Value<String> toolsSummary;
  final Value<String> description;
  final Value<String> transport;
  final Value<String> argsJson;
  final Value<String> envJson;
  final Value<String> authHeader;
  final Value<bool> enabled;
  final Value<String> discoveredToolsJson;
  final Value<String> discoveredResourcesJson;
  final Value<String> discoveredPromptsJson;
  final Value<String?> lastError;
  final Value<int?> lastCheckedAt;
  final Value<int> rowid;
  const AgentMcpServersCompanion({
    this.id = const Value.absent(),
    this.agentId = const Value.absent(),
    this.name = const Value.absent(),
    this.endpoint = const Value.absent(),
    this.status = const Value.absent(),
    this.toolsSummary = const Value.absent(),
    this.description = const Value.absent(),
    this.transport = const Value.absent(),
    this.argsJson = const Value.absent(),
    this.envJson = const Value.absent(),
    this.authHeader = const Value.absent(),
    this.enabled = const Value.absent(),
    this.discoveredToolsJson = const Value.absent(),
    this.discoveredResourcesJson = const Value.absent(),
    this.discoveredPromptsJson = const Value.absent(),
    this.lastError = const Value.absent(),
    this.lastCheckedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentMcpServersCompanion.insert({
    required String id,
    required String agentId,
    required String name,
    required String endpoint,
    this.status = const Value.absent(),
    this.toolsSummary = const Value.absent(),
    this.description = const Value.absent(),
    this.transport = const Value.absent(),
    this.argsJson = const Value.absent(),
    this.envJson = const Value.absent(),
    this.authHeader = const Value.absent(),
    this.enabled = const Value.absent(),
    this.discoveredToolsJson = const Value.absent(),
    this.discoveredResourcesJson = const Value.absent(),
    this.discoveredPromptsJson = const Value.absent(),
    this.lastError = const Value.absent(),
    this.lastCheckedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       agentId = Value(agentId),
       name = Value(name),
       endpoint = Value(endpoint);
  static Insertable<AgentMcpServerRow> custom({
    Expression<String>? id,
    Expression<String>? agentId,
    Expression<String>? name,
    Expression<String>? endpoint,
    Expression<String>? status,
    Expression<String>? toolsSummary,
    Expression<String>? description,
    Expression<String>? transport,
    Expression<String>? argsJson,
    Expression<String>? envJson,
    Expression<String>? authHeader,
    Expression<bool>? enabled,
    Expression<String>? discoveredToolsJson,
    Expression<String>? discoveredResourcesJson,
    Expression<String>? discoveredPromptsJson,
    Expression<String>? lastError,
    Expression<int>? lastCheckedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (agentId != null) 'agent_id': agentId,
      if (name != null) 'name': name,
      if (endpoint != null) 'endpoint': endpoint,
      if (status != null) 'status': status,
      if (toolsSummary != null) 'tools_summary': toolsSummary,
      if (description != null) 'description': description,
      if (transport != null) 'transport': transport,
      if (argsJson != null) 'args_json': argsJson,
      if (envJson != null) 'env_json': envJson,
      if (authHeader != null) 'auth_header': authHeader,
      if (enabled != null) 'enabled': enabled,
      if (discoveredToolsJson != null)
        'discovered_tools_json': discoveredToolsJson,
      if (discoveredResourcesJson != null)
        'discovered_resources_json': discoveredResourcesJson,
      if (discoveredPromptsJson != null)
        'discovered_prompts_json': discoveredPromptsJson,
      if (lastError != null) 'last_error': lastError,
      if (lastCheckedAt != null) 'last_checked_at': lastCheckedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AgentMcpServersCompanion copyWith({
    Value<String>? id,
    Value<String>? agentId,
    Value<String>? name,
    Value<String>? endpoint,
    Value<String>? status,
    Value<String>? toolsSummary,
    Value<String>? description,
    Value<String>? transport,
    Value<String>? argsJson,
    Value<String>? envJson,
    Value<String>? authHeader,
    Value<bool>? enabled,
    Value<String>? discoveredToolsJson,
    Value<String>? discoveredResourcesJson,
    Value<String>? discoveredPromptsJson,
    Value<String?>? lastError,
    Value<int?>? lastCheckedAt,
    Value<int>? rowid,
  }) {
    return AgentMcpServersCompanion(
      id: id ?? this.id,
      agentId: agentId ?? this.agentId,
      name: name ?? this.name,
      endpoint: endpoint ?? this.endpoint,
      status: status ?? this.status,
      toolsSummary: toolsSummary ?? this.toolsSummary,
      description: description ?? this.description,
      transport: transport ?? this.transport,
      argsJson: argsJson ?? this.argsJson,
      envJson: envJson ?? this.envJson,
      authHeader: authHeader ?? this.authHeader,
      enabled: enabled ?? this.enabled,
      discoveredToolsJson: discoveredToolsJson ?? this.discoveredToolsJson,
      discoveredResourcesJson:
          discoveredResourcesJson ?? this.discoveredResourcesJson,
      discoveredPromptsJson:
          discoveredPromptsJson ?? this.discoveredPromptsJson,
      lastError: lastError ?? this.lastError,
      lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (agentId.present) {
      map['agent_id'] = Variable<String>(agentId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (endpoint.present) {
      map['endpoint'] = Variable<String>(endpoint.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (toolsSummary.present) {
      map['tools_summary'] = Variable<String>(toolsSummary.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (transport.present) {
      map['transport'] = Variable<String>(transport.value);
    }
    if (argsJson.present) {
      map['args_json'] = Variable<String>(argsJson.value);
    }
    if (envJson.present) {
      map['env_json'] = Variable<String>(envJson.value);
    }
    if (authHeader.present) {
      map['auth_header'] = Variable<String>(authHeader.value);
    }
    if (enabled.present) {
      map['enabled'] = Variable<bool>(enabled.value);
    }
    if (discoveredToolsJson.present) {
      map['discovered_tools_json'] = Variable<String>(
        discoveredToolsJson.value,
      );
    }
    if (discoveredResourcesJson.present) {
      map['discovered_resources_json'] = Variable<String>(
        discoveredResourcesJson.value,
      );
    }
    if (discoveredPromptsJson.present) {
      map['discovered_prompts_json'] = Variable<String>(
        discoveredPromptsJson.value,
      );
    }
    if (lastError.present) {
      map['last_error'] = Variable<String>(lastError.value);
    }
    if (lastCheckedAt.present) {
      map['last_checked_at'] = Variable<int>(lastCheckedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AgentMcpServersCompanion(')
          ..write('id: $id, ')
          ..write('agentId: $agentId, ')
          ..write('name: $name, ')
          ..write('endpoint: $endpoint, ')
          ..write('status: $status, ')
          ..write('toolsSummary: $toolsSummary, ')
          ..write('description: $description, ')
          ..write('transport: $transport, ')
          ..write('argsJson: $argsJson, ')
          ..write('envJson: $envJson, ')
          ..write('authHeader: $authHeader, ')
          ..write('enabled: $enabled, ')
          ..write('discoveredToolsJson: $discoveredToolsJson, ')
          ..write('discoveredResourcesJson: $discoveredResourcesJson, ')
          ..write('discoveredPromptsJson: $discoveredPromptsJson, ')
          ..write('lastError: $lastError, ')
          ..write('lastCheckedAt: $lastCheckedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AgentKnowledgeFilesTable extends AgentKnowledgeFiles
    with TableInfo<$AgentKnowledgeFilesTable, AgentKnowledgeFileRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AgentKnowledgeFilesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _agentIdMeta = const VerificationMeta(
    'agentId',
  );
  @override
  late final GeneratedColumn<String> agentId = GeneratedColumn<String>(
    'agent_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceTypeMeta = const VerificationMeta(
    'sourceType',
  );
  @override
  late final GeneratedColumn<String> sourceType = GeneratedColumn<String>(
    'source_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sizeLabelMeta = const VerificationMeta(
    'sizeLabel',
  );
  @override
  late final GeneratedColumn<String> sizeLabel = GeneratedColumn<String>(
    'size_label',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _indexedMeta = const VerificationMeta(
    'indexed',
  );
  @override
  late final GeneratedColumn<bool> indexed = GeneratedColumn<bool>(
    'indexed',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("indexed" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _filePathMeta = const VerificationMeta(
    'filePath',
  );
  @override
  late final GeneratedColumn<String> filePath = GeneratedColumn<String>(
    'file_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _contentExcerptMeta = const VerificationMeta(
    'contentExcerpt',
  );
  @override
  late final GeneratedColumn<String> contentExcerpt = GeneratedColumn<String>(
    'content_excerpt',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _indexErrorMeta = const VerificationMeta(
    'indexError',
  );
  @override
  late final GeneratedColumn<String> indexError = GeneratedColumn<String>(
    'index_error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    agentId,
    name,
    sourceType,
    sizeLabel,
    indexed,
    filePath,
    contentExcerpt,
    indexError,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'agent_knowledge_files';
  @override
  VerificationContext validateIntegrity(
    Insertable<AgentKnowledgeFileRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('agent_id')) {
      context.handle(
        _agentIdMeta,
        agentId.isAcceptableOrUnknown(data['agent_id']!, _agentIdMeta),
      );
    } else if (isInserting) {
      context.missing(_agentIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('source_type')) {
      context.handle(
        _sourceTypeMeta,
        sourceType.isAcceptableOrUnknown(data['source_type']!, _sourceTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceTypeMeta);
    }
    if (data.containsKey('size_label')) {
      context.handle(
        _sizeLabelMeta,
        sizeLabel.isAcceptableOrUnknown(data['size_label']!, _sizeLabelMeta),
      );
    } else if (isInserting) {
      context.missing(_sizeLabelMeta);
    }
    if (data.containsKey('indexed')) {
      context.handle(
        _indexedMeta,
        indexed.isAcceptableOrUnknown(data['indexed']!, _indexedMeta),
      );
    }
    if (data.containsKey('file_path')) {
      context.handle(
        _filePathMeta,
        filePath.isAcceptableOrUnknown(data['file_path']!, _filePathMeta),
      );
    }
    if (data.containsKey('content_excerpt')) {
      context.handle(
        _contentExcerptMeta,
        contentExcerpt.isAcceptableOrUnknown(
          data['content_excerpt']!,
          _contentExcerptMeta,
        ),
      );
    }
    if (data.containsKey('index_error')) {
      context.handle(
        _indexErrorMeta,
        indexError.isAcceptableOrUnknown(data['index_error']!, _indexErrorMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AgentKnowledgeFileRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AgentKnowledgeFileRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      agentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}agent_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      sourceType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_type'],
      )!,
      sizeLabel: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}size_label'],
      )!,
      indexed: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}indexed'],
      )!,
      filePath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}file_path'],
      )!,
      contentExcerpt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content_excerpt'],
      )!,
      indexError: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}index_error'],
      ),
    );
  }

  @override
  $AgentKnowledgeFilesTable createAlias(String alias) {
    return $AgentKnowledgeFilesTable(attachedDatabase, alias);
  }
}

class AgentKnowledgeFileRow extends DataClass
    implements Insertable<AgentKnowledgeFileRow> {
  final String id;
  final String agentId;
  final String name;
  final String sourceType;
  final String sizeLabel;
  final bool indexed;
  final String filePath;
  final String contentExcerpt;
  final String? indexError;
  const AgentKnowledgeFileRow({
    required this.id,
    required this.agentId,
    required this.name,
    required this.sourceType,
    required this.sizeLabel,
    required this.indexed,
    required this.filePath,
    required this.contentExcerpt,
    this.indexError,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['agent_id'] = Variable<String>(agentId);
    map['name'] = Variable<String>(name);
    map['source_type'] = Variable<String>(sourceType);
    map['size_label'] = Variable<String>(sizeLabel);
    map['indexed'] = Variable<bool>(indexed);
    map['file_path'] = Variable<String>(filePath);
    map['content_excerpt'] = Variable<String>(contentExcerpt);
    if (!nullToAbsent || indexError != null) {
      map['index_error'] = Variable<String>(indexError);
    }
    return map;
  }

  AgentKnowledgeFilesCompanion toCompanion(bool nullToAbsent) {
    return AgentKnowledgeFilesCompanion(
      id: Value(id),
      agentId: Value(agentId),
      name: Value(name),
      sourceType: Value(sourceType),
      sizeLabel: Value(sizeLabel),
      indexed: Value(indexed),
      filePath: Value(filePath),
      contentExcerpt: Value(contentExcerpt),
      indexError: indexError == null && nullToAbsent
          ? const Value.absent()
          : Value(indexError),
    );
  }

  factory AgentKnowledgeFileRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AgentKnowledgeFileRow(
      id: serializer.fromJson<String>(json['id']),
      agentId: serializer.fromJson<String>(json['agentId']),
      name: serializer.fromJson<String>(json['name']),
      sourceType: serializer.fromJson<String>(json['sourceType']),
      sizeLabel: serializer.fromJson<String>(json['sizeLabel']),
      indexed: serializer.fromJson<bool>(json['indexed']),
      filePath: serializer.fromJson<String>(json['filePath']),
      contentExcerpt: serializer.fromJson<String>(json['contentExcerpt']),
      indexError: serializer.fromJson<String?>(json['indexError']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'agentId': serializer.toJson<String>(agentId),
      'name': serializer.toJson<String>(name),
      'sourceType': serializer.toJson<String>(sourceType),
      'sizeLabel': serializer.toJson<String>(sizeLabel),
      'indexed': serializer.toJson<bool>(indexed),
      'filePath': serializer.toJson<String>(filePath),
      'contentExcerpt': serializer.toJson<String>(contentExcerpt),
      'indexError': serializer.toJson<String?>(indexError),
    };
  }

  AgentKnowledgeFileRow copyWith({
    String? id,
    String? agentId,
    String? name,
    String? sourceType,
    String? sizeLabel,
    bool? indexed,
    String? filePath,
    String? contentExcerpt,
    Value<String?> indexError = const Value.absent(),
  }) => AgentKnowledgeFileRow(
    id: id ?? this.id,
    agentId: agentId ?? this.agentId,
    name: name ?? this.name,
    sourceType: sourceType ?? this.sourceType,
    sizeLabel: sizeLabel ?? this.sizeLabel,
    indexed: indexed ?? this.indexed,
    filePath: filePath ?? this.filePath,
    contentExcerpt: contentExcerpt ?? this.contentExcerpt,
    indexError: indexError.present ? indexError.value : this.indexError,
  );
  AgentKnowledgeFileRow copyWithCompanion(AgentKnowledgeFilesCompanion data) {
    return AgentKnowledgeFileRow(
      id: data.id.present ? data.id.value : this.id,
      agentId: data.agentId.present ? data.agentId.value : this.agentId,
      name: data.name.present ? data.name.value : this.name,
      sourceType: data.sourceType.present
          ? data.sourceType.value
          : this.sourceType,
      sizeLabel: data.sizeLabel.present ? data.sizeLabel.value : this.sizeLabel,
      indexed: data.indexed.present ? data.indexed.value : this.indexed,
      filePath: data.filePath.present ? data.filePath.value : this.filePath,
      contentExcerpt: data.contentExcerpt.present
          ? data.contentExcerpt.value
          : this.contentExcerpt,
      indexError: data.indexError.present
          ? data.indexError.value
          : this.indexError,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AgentKnowledgeFileRow(')
          ..write('id: $id, ')
          ..write('agentId: $agentId, ')
          ..write('name: $name, ')
          ..write('sourceType: $sourceType, ')
          ..write('sizeLabel: $sizeLabel, ')
          ..write('indexed: $indexed, ')
          ..write('filePath: $filePath, ')
          ..write('contentExcerpt: $contentExcerpt, ')
          ..write('indexError: $indexError')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    agentId,
    name,
    sourceType,
    sizeLabel,
    indexed,
    filePath,
    contentExcerpt,
    indexError,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentKnowledgeFileRow &&
          other.id == this.id &&
          other.agentId == this.agentId &&
          other.name == this.name &&
          other.sourceType == this.sourceType &&
          other.sizeLabel == this.sizeLabel &&
          other.indexed == this.indexed &&
          other.filePath == this.filePath &&
          other.contentExcerpt == this.contentExcerpt &&
          other.indexError == this.indexError);
}

class AgentKnowledgeFilesCompanion
    extends UpdateCompanion<AgentKnowledgeFileRow> {
  final Value<String> id;
  final Value<String> agentId;
  final Value<String> name;
  final Value<String> sourceType;
  final Value<String> sizeLabel;
  final Value<bool> indexed;
  final Value<String> filePath;
  final Value<String> contentExcerpt;
  final Value<String?> indexError;
  final Value<int> rowid;
  const AgentKnowledgeFilesCompanion({
    this.id = const Value.absent(),
    this.agentId = const Value.absent(),
    this.name = const Value.absent(),
    this.sourceType = const Value.absent(),
    this.sizeLabel = const Value.absent(),
    this.indexed = const Value.absent(),
    this.filePath = const Value.absent(),
    this.contentExcerpt = const Value.absent(),
    this.indexError = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentKnowledgeFilesCompanion.insert({
    required String id,
    required String agentId,
    required String name,
    required String sourceType,
    required String sizeLabel,
    this.indexed = const Value.absent(),
    this.filePath = const Value.absent(),
    this.contentExcerpt = const Value.absent(),
    this.indexError = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       agentId = Value(agentId),
       name = Value(name),
       sourceType = Value(sourceType),
       sizeLabel = Value(sizeLabel);
  static Insertable<AgentKnowledgeFileRow> custom({
    Expression<String>? id,
    Expression<String>? agentId,
    Expression<String>? name,
    Expression<String>? sourceType,
    Expression<String>? sizeLabel,
    Expression<bool>? indexed,
    Expression<String>? filePath,
    Expression<String>? contentExcerpt,
    Expression<String>? indexError,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (agentId != null) 'agent_id': agentId,
      if (name != null) 'name': name,
      if (sourceType != null) 'source_type': sourceType,
      if (sizeLabel != null) 'size_label': sizeLabel,
      if (indexed != null) 'indexed': indexed,
      if (filePath != null) 'file_path': filePath,
      if (contentExcerpt != null) 'content_excerpt': contentExcerpt,
      if (indexError != null) 'index_error': indexError,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AgentKnowledgeFilesCompanion copyWith({
    Value<String>? id,
    Value<String>? agentId,
    Value<String>? name,
    Value<String>? sourceType,
    Value<String>? sizeLabel,
    Value<bool>? indexed,
    Value<String>? filePath,
    Value<String>? contentExcerpt,
    Value<String?>? indexError,
    Value<int>? rowid,
  }) {
    return AgentKnowledgeFilesCompanion(
      id: id ?? this.id,
      agentId: agentId ?? this.agentId,
      name: name ?? this.name,
      sourceType: sourceType ?? this.sourceType,
      sizeLabel: sizeLabel ?? this.sizeLabel,
      indexed: indexed ?? this.indexed,
      filePath: filePath ?? this.filePath,
      contentExcerpt: contentExcerpt ?? this.contentExcerpt,
      indexError: indexError ?? this.indexError,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (agentId.present) {
      map['agent_id'] = Variable<String>(agentId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (sourceType.present) {
      map['source_type'] = Variable<String>(sourceType.value);
    }
    if (sizeLabel.present) {
      map['size_label'] = Variable<String>(sizeLabel.value);
    }
    if (indexed.present) {
      map['indexed'] = Variable<bool>(indexed.value);
    }
    if (filePath.present) {
      map['file_path'] = Variable<String>(filePath.value);
    }
    if (contentExcerpt.present) {
      map['content_excerpt'] = Variable<String>(contentExcerpt.value);
    }
    if (indexError.present) {
      map['index_error'] = Variable<String>(indexError.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AgentKnowledgeFilesCompanion(')
          ..write('id: $id, ')
          ..write('agentId: $agentId, ')
          ..write('name: $name, ')
          ..write('sourceType: $sourceType, ')
          ..write('sizeLabel: $sizeLabel, ')
          ..write('indexed: $indexed, ')
          ..write('filePath: $filePath, ')
          ..write('contentExcerpt: $contentExcerpt, ')
          ..write('indexError: $indexError, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AgentExecutionLogsTable extends AgentExecutionLogs
    with TableInfo<$AgentExecutionLogsTable, AgentExecutionLogRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AgentExecutionLogsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _agentIdMeta = const VerificationMeta(
    'agentId',
  );
  @override
  late final GeneratedColumn<String> agentId = GeneratedColumn<String>(
    'agent_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _workspaceIdMeta = const VerificationMeta(
    'workspaceId',
  );
  @override
  late final GeneratedColumn<String> workspaceId = GeneratedColumn<String>(
    'workspace_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _executionTypeMeta = const VerificationMeta(
    'executionType',
  );
  @override
  late final GeneratedColumn<String> executionType = GeneratedColumn<String>(
    'execution_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _summaryMeta = const VerificationMeta(
    'summary',
  );
  @override
  late final GeneratedColumn<String> summary = GeneratedColumn<String>(
    'summary',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modelRefMeta = const VerificationMeta(
    'modelRef',
  );
  @override
  late final GeneratedColumn<String> modelRef = GeneratedColumn<String>(
    'model_ref',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _toolRefMeta = const VerificationMeta(
    'toolRef',
  );
  @override
  late final GeneratedColumn<String> toolRef = GeneratedColumn<String>(
    'tool_ref',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _peerAgentIdMeta = const VerificationMeta(
    'peerAgentId',
  );
  @override
  late final GeneratedColumn<String> peerAgentId = GeneratedColumn<String>(
    'peer_agent_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _errorDetailMeta = const VerificationMeta(
    'errorDetail',
  );
  @override
  late final GeneratedColumn<String> errorDetail = GeneratedColumn<String>(
    'error_detail',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _eventsJsonMeta = const VerificationMeta(
    'eventsJson',
  );
  @override
  late final GeneratedColumn<String> eventsJson = GeneratedColumn<String>(
    'events_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _startedAtMeta = const VerificationMeta(
    'startedAt',
  );
  @override
  late final GeneratedColumn<int> startedAt = GeneratedColumn<int>(
    'started_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _completedAtMeta = const VerificationMeta(
    'completedAt',
  );
  @override
  late final GeneratedColumn<int> completedAt = GeneratedColumn<int>(
    'completed_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _durationMsMeta = const VerificationMeta(
    'durationMs',
  );
  @override
  late final GeneratedColumn<int> durationMs = GeneratedColumn<int>(
    'duration_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    agentId,
    workspaceId,
    executionType,
    status,
    summary,
    modelRef,
    toolRef,
    peerAgentId,
    errorDetail,
    eventsJson,
    startedAt,
    completedAt,
    durationMs,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'agent_execution_logs';
  @override
  VerificationContext validateIntegrity(
    Insertable<AgentExecutionLogRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('agent_id')) {
      context.handle(
        _agentIdMeta,
        agentId.isAcceptableOrUnknown(data['agent_id']!, _agentIdMeta),
      );
    } else if (isInserting) {
      context.missing(_agentIdMeta);
    }
    if (data.containsKey('workspace_id')) {
      context.handle(
        _workspaceIdMeta,
        workspaceId.isAcceptableOrUnknown(
          data['workspace_id']!,
          _workspaceIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_workspaceIdMeta);
    }
    if (data.containsKey('execution_type')) {
      context.handle(
        _executionTypeMeta,
        executionType.isAcceptableOrUnknown(
          data['execution_type']!,
          _executionTypeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_executionTypeMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('summary')) {
      context.handle(
        _summaryMeta,
        summary.isAcceptableOrUnknown(data['summary']!, _summaryMeta),
      );
    } else if (isInserting) {
      context.missing(_summaryMeta);
    }
    if (data.containsKey('model_ref')) {
      context.handle(
        _modelRefMeta,
        modelRef.isAcceptableOrUnknown(data['model_ref']!, _modelRefMeta),
      );
    }
    if (data.containsKey('tool_ref')) {
      context.handle(
        _toolRefMeta,
        toolRef.isAcceptableOrUnknown(data['tool_ref']!, _toolRefMeta),
      );
    }
    if (data.containsKey('peer_agent_id')) {
      context.handle(
        _peerAgentIdMeta,
        peerAgentId.isAcceptableOrUnknown(
          data['peer_agent_id']!,
          _peerAgentIdMeta,
        ),
      );
    }
    if (data.containsKey('error_detail')) {
      context.handle(
        _errorDetailMeta,
        errorDetail.isAcceptableOrUnknown(
          data['error_detail']!,
          _errorDetailMeta,
        ),
      );
    }
    if (data.containsKey('events_json')) {
      context.handle(
        _eventsJsonMeta,
        eventsJson.isAcceptableOrUnknown(data['events_json']!, _eventsJsonMeta),
      );
    }
    if (data.containsKey('started_at')) {
      context.handle(
        _startedAtMeta,
        startedAt.isAcceptableOrUnknown(data['started_at']!, _startedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_startedAtMeta);
    }
    if (data.containsKey('completed_at')) {
      context.handle(
        _completedAtMeta,
        completedAt.isAcceptableOrUnknown(
          data['completed_at']!,
          _completedAtMeta,
        ),
      );
    }
    if (data.containsKey('duration_ms')) {
      context.handle(
        _durationMsMeta,
        durationMs.isAcceptableOrUnknown(data['duration_ms']!, _durationMsMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AgentExecutionLogRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AgentExecutionLogRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      agentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}agent_id'],
      )!,
      workspaceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}workspace_id'],
      )!,
      executionType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}execution_type'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      summary: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}summary'],
      )!,
      modelRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model_ref'],
      ),
      toolRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tool_ref'],
      ),
      peerAgentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}peer_agent_id'],
      ),
      errorDetail: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}error_detail'],
      ),
      eventsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}events_json'],
      )!,
      startedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}started_at'],
      )!,
      completedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}completed_at'],
      ),
      durationMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_ms'],
      ),
    );
  }

  @override
  $AgentExecutionLogsTable createAlias(String alias) {
    return $AgentExecutionLogsTable(attachedDatabase, alias);
  }
}

class AgentExecutionLogRow extends DataClass
    implements Insertable<AgentExecutionLogRow> {
  final String id;
  final String agentId;
  final String workspaceId;
  final String executionType;
  final String status;
  final String summary;
  final String? modelRef;
  final String? toolRef;
  final String? peerAgentId;
  final String? errorDetail;
  final String eventsJson;
  final int startedAt;
  final int? completedAt;
  final int? durationMs;
  const AgentExecutionLogRow({
    required this.id,
    required this.agentId,
    required this.workspaceId,
    required this.executionType,
    required this.status,
    required this.summary,
    this.modelRef,
    this.toolRef,
    this.peerAgentId,
    this.errorDetail,
    required this.eventsJson,
    required this.startedAt,
    this.completedAt,
    this.durationMs,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['agent_id'] = Variable<String>(agentId);
    map['workspace_id'] = Variable<String>(workspaceId);
    map['execution_type'] = Variable<String>(executionType);
    map['status'] = Variable<String>(status);
    map['summary'] = Variable<String>(summary);
    if (!nullToAbsent || modelRef != null) {
      map['model_ref'] = Variable<String>(modelRef);
    }
    if (!nullToAbsent || toolRef != null) {
      map['tool_ref'] = Variable<String>(toolRef);
    }
    if (!nullToAbsent || peerAgentId != null) {
      map['peer_agent_id'] = Variable<String>(peerAgentId);
    }
    if (!nullToAbsent || errorDetail != null) {
      map['error_detail'] = Variable<String>(errorDetail);
    }
    map['events_json'] = Variable<String>(eventsJson);
    map['started_at'] = Variable<int>(startedAt);
    if (!nullToAbsent || completedAt != null) {
      map['completed_at'] = Variable<int>(completedAt);
    }
    if (!nullToAbsent || durationMs != null) {
      map['duration_ms'] = Variable<int>(durationMs);
    }
    return map;
  }

  AgentExecutionLogsCompanion toCompanion(bool nullToAbsent) {
    return AgentExecutionLogsCompanion(
      id: Value(id),
      agentId: Value(agentId),
      workspaceId: Value(workspaceId),
      executionType: Value(executionType),
      status: Value(status),
      summary: Value(summary),
      modelRef: modelRef == null && nullToAbsent
          ? const Value.absent()
          : Value(modelRef),
      toolRef: toolRef == null && nullToAbsent
          ? const Value.absent()
          : Value(toolRef),
      peerAgentId: peerAgentId == null && nullToAbsent
          ? const Value.absent()
          : Value(peerAgentId),
      errorDetail: errorDetail == null && nullToAbsent
          ? const Value.absent()
          : Value(errorDetail),
      eventsJson: Value(eventsJson),
      startedAt: Value(startedAt),
      completedAt: completedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(completedAt),
      durationMs: durationMs == null && nullToAbsent
          ? const Value.absent()
          : Value(durationMs),
    );
  }

  factory AgentExecutionLogRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AgentExecutionLogRow(
      id: serializer.fromJson<String>(json['id']),
      agentId: serializer.fromJson<String>(json['agentId']),
      workspaceId: serializer.fromJson<String>(json['workspaceId']),
      executionType: serializer.fromJson<String>(json['executionType']),
      status: serializer.fromJson<String>(json['status']),
      summary: serializer.fromJson<String>(json['summary']),
      modelRef: serializer.fromJson<String?>(json['modelRef']),
      toolRef: serializer.fromJson<String?>(json['toolRef']),
      peerAgentId: serializer.fromJson<String?>(json['peerAgentId']),
      errorDetail: serializer.fromJson<String?>(json['errorDetail']),
      eventsJson: serializer.fromJson<String>(json['eventsJson']),
      startedAt: serializer.fromJson<int>(json['startedAt']),
      completedAt: serializer.fromJson<int?>(json['completedAt']),
      durationMs: serializer.fromJson<int?>(json['durationMs']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'agentId': serializer.toJson<String>(agentId),
      'workspaceId': serializer.toJson<String>(workspaceId),
      'executionType': serializer.toJson<String>(executionType),
      'status': serializer.toJson<String>(status),
      'summary': serializer.toJson<String>(summary),
      'modelRef': serializer.toJson<String?>(modelRef),
      'toolRef': serializer.toJson<String?>(toolRef),
      'peerAgentId': serializer.toJson<String?>(peerAgentId),
      'errorDetail': serializer.toJson<String?>(errorDetail),
      'eventsJson': serializer.toJson<String>(eventsJson),
      'startedAt': serializer.toJson<int>(startedAt),
      'completedAt': serializer.toJson<int?>(completedAt),
      'durationMs': serializer.toJson<int?>(durationMs),
    };
  }

  AgentExecutionLogRow copyWith({
    String? id,
    String? agentId,
    String? workspaceId,
    String? executionType,
    String? status,
    String? summary,
    Value<String?> modelRef = const Value.absent(),
    Value<String?> toolRef = const Value.absent(),
    Value<String?> peerAgentId = const Value.absent(),
    Value<String?> errorDetail = const Value.absent(),
    String? eventsJson,
    int? startedAt,
    Value<int?> completedAt = const Value.absent(),
    Value<int?> durationMs = const Value.absent(),
  }) => AgentExecutionLogRow(
    id: id ?? this.id,
    agentId: agentId ?? this.agentId,
    workspaceId: workspaceId ?? this.workspaceId,
    executionType: executionType ?? this.executionType,
    status: status ?? this.status,
    summary: summary ?? this.summary,
    modelRef: modelRef.present ? modelRef.value : this.modelRef,
    toolRef: toolRef.present ? toolRef.value : this.toolRef,
    peerAgentId: peerAgentId.present ? peerAgentId.value : this.peerAgentId,
    errorDetail: errorDetail.present ? errorDetail.value : this.errorDetail,
    eventsJson: eventsJson ?? this.eventsJson,
    startedAt: startedAt ?? this.startedAt,
    completedAt: completedAt.present ? completedAt.value : this.completedAt,
    durationMs: durationMs.present ? durationMs.value : this.durationMs,
  );
  AgentExecutionLogRow copyWithCompanion(AgentExecutionLogsCompanion data) {
    return AgentExecutionLogRow(
      id: data.id.present ? data.id.value : this.id,
      agentId: data.agentId.present ? data.agentId.value : this.agentId,
      workspaceId: data.workspaceId.present
          ? data.workspaceId.value
          : this.workspaceId,
      executionType: data.executionType.present
          ? data.executionType.value
          : this.executionType,
      status: data.status.present ? data.status.value : this.status,
      summary: data.summary.present ? data.summary.value : this.summary,
      modelRef: data.modelRef.present ? data.modelRef.value : this.modelRef,
      toolRef: data.toolRef.present ? data.toolRef.value : this.toolRef,
      peerAgentId: data.peerAgentId.present
          ? data.peerAgentId.value
          : this.peerAgentId,
      errorDetail: data.errorDetail.present
          ? data.errorDetail.value
          : this.errorDetail,
      eventsJson: data.eventsJson.present
          ? data.eventsJson.value
          : this.eventsJson,
      startedAt: data.startedAt.present ? data.startedAt.value : this.startedAt,
      completedAt: data.completedAt.present
          ? data.completedAt.value
          : this.completedAt,
      durationMs: data.durationMs.present
          ? data.durationMs.value
          : this.durationMs,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AgentExecutionLogRow(')
          ..write('id: $id, ')
          ..write('agentId: $agentId, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('executionType: $executionType, ')
          ..write('status: $status, ')
          ..write('summary: $summary, ')
          ..write('modelRef: $modelRef, ')
          ..write('toolRef: $toolRef, ')
          ..write('peerAgentId: $peerAgentId, ')
          ..write('errorDetail: $errorDetail, ')
          ..write('eventsJson: $eventsJson, ')
          ..write('startedAt: $startedAt, ')
          ..write('completedAt: $completedAt, ')
          ..write('durationMs: $durationMs')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    agentId,
    workspaceId,
    executionType,
    status,
    summary,
    modelRef,
    toolRef,
    peerAgentId,
    errorDetail,
    eventsJson,
    startedAt,
    completedAt,
    durationMs,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentExecutionLogRow &&
          other.id == this.id &&
          other.agentId == this.agentId &&
          other.workspaceId == this.workspaceId &&
          other.executionType == this.executionType &&
          other.status == this.status &&
          other.summary == this.summary &&
          other.modelRef == this.modelRef &&
          other.toolRef == this.toolRef &&
          other.peerAgentId == this.peerAgentId &&
          other.errorDetail == this.errorDetail &&
          other.eventsJson == this.eventsJson &&
          other.startedAt == this.startedAt &&
          other.completedAt == this.completedAt &&
          other.durationMs == this.durationMs);
}

class AgentExecutionLogsCompanion
    extends UpdateCompanion<AgentExecutionLogRow> {
  final Value<String> id;
  final Value<String> agentId;
  final Value<String> workspaceId;
  final Value<String> executionType;
  final Value<String> status;
  final Value<String> summary;
  final Value<String?> modelRef;
  final Value<String?> toolRef;
  final Value<String?> peerAgentId;
  final Value<String?> errorDetail;
  final Value<String> eventsJson;
  final Value<int> startedAt;
  final Value<int?> completedAt;
  final Value<int?> durationMs;
  final Value<int> rowid;
  const AgentExecutionLogsCompanion({
    this.id = const Value.absent(),
    this.agentId = const Value.absent(),
    this.workspaceId = const Value.absent(),
    this.executionType = const Value.absent(),
    this.status = const Value.absent(),
    this.summary = const Value.absent(),
    this.modelRef = const Value.absent(),
    this.toolRef = const Value.absent(),
    this.peerAgentId = const Value.absent(),
    this.errorDetail = const Value.absent(),
    this.eventsJson = const Value.absent(),
    this.startedAt = const Value.absent(),
    this.completedAt = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentExecutionLogsCompanion.insert({
    required String id,
    required String agentId,
    required String workspaceId,
    required String executionType,
    required String status,
    required String summary,
    this.modelRef = const Value.absent(),
    this.toolRef = const Value.absent(),
    this.peerAgentId = const Value.absent(),
    this.errorDetail = const Value.absent(),
    this.eventsJson = const Value.absent(),
    required int startedAt,
    this.completedAt = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       agentId = Value(agentId),
       workspaceId = Value(workspaceId),
       executionType = Value(executionType),
       status = Value(status),
       summary = Value(summary),
       startedAt = Value(startedAt);
  static Insertable<AgentExecutionLogRow> custom({
    Expression<String>? id,
    Expression<String>? agentId,
    Expression<String>? workspaceId,
    Expression<String>? executionType,
    Expression<String>? status,
    Expression<String>? summary,
    Expression<String>? modelRef,
    Expression<String>? toolRef,
    Expression<String>? peerAgentId,
    Expression<String>? errorDetail,
    Expression<String>? eventsJson,
    Expression<int>? startedAt,
    Expression<int>? completedAt,
    Expression<int>? durationMs,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (agentId != null) 'agent_id': agentId,
      if (workspaceId != null) 'workspace_id': workspaceId,
      if (executionType != null) 'execution_type': executionType,
      if (status != null) 'status': status,
      if (summary != null) 'summary': summary,
      if (modelRef != null) 'model_ref': modelRef,
      if (toolRef != null) 'tool_ref': toolRef,
      if (peerAgentId != null) 'peer_agent_id': peerAgentId,
      if (errorDetail != null) 'error_detail': errorDetail,
      if (eventsJson != null) 'events_json': eventsJson,
      if (startedAt != null) 'started_at': startedAt,
      if (completedAt != null) 'completed_at': completedAt,
      if (durationMs != null) 'duration_ms': durationMs,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AgentExecutionLogsCompanion copyWith({
    Value<String>? id,
    Value<String>? agentId,
    Value<String>? workspaceId,
    Value<String>? executionType,
    Value<String>? status,
    Value<String>? summary,
    Value<String?>? modelRef,
    Value<String?>? toolRef,
    Value<String?>? peerAgentId,
    Value<String?>? errorDetail,
    Value<String>? eventsJson,
    Value<int>? startedAt,
    Value<int?>? completedAt,
    Value<int?>? durationMs,
    Value<int>? rowid,
  }) {
    return AgentExecutionLogsCompanion(
      id: id ?? this.id,
      agentId: agentId ?? this.agentId,
      workspaceId: workspaceId ?? this.workspaceId,
      executionType: executionType ?? this.executionType,
      status: status ?? this.status,
      summary: summary ?? this.summary,
      modelRef: modelRef ?? this.modelRef,
      toolRef: toolRef ?? this.toolRef,
      peerAgentId: peerAgentId ?? this.peerAgentId,
      errorDetail: errorDetail ?? this.errorDetail,
      eventsJson: eventsJson ?? this.eventsJson,
      startedAt: startedAt ?? this.startedAt,
      completedAt: completedAt ?? this.completedAt,
      durationMs: durationMs ?? this.durationMs,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (agentId.present) {
      map['agent_id'] = Variable<String>(agentId.value);
    }
    if (workspaceId.present) {
      map['workspace_id'] = Variable<String>(workspaceId.value);
    }
    if (executionType.present) {
      map['execution_type'] = Variable<String>(executionType.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (summary.present) {
      map['summary'] = Variable<String>(summary.value);
    }
    if (modelRef.present) {
      map['model_ref'] = Variable<String>(modelRef.value);
    }
    if (toolRef.present) {
      map['tool_ref'] = Variable<String>(toolRef.value);
    }
    if (peerAgentId.present) {
      map['peer_agent_id'] = Variable<String>(peerAgentId.value);
    }
    if (errorDetail.present) {
      map['error_detail'] = Variable<String>(errorDetail.value);
    }
    if (eventsJson.present) {
      map['events_json'] = Variable<String>(eventsJson.value);
    }
    if (startedAt.present) {
      map['started_at'] = Variable<int>(startedAt.value);
    }
    if (completedAt.present) {
      map['completed_at'] = Variable<int>(completedAt.value);
    }
    if (durationMs.present) {
      map['duration_ms'] = Variable<int>(durationMs.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AgentExecutionLogsCompanion(')
          ..write('id: $id, ')
          ..write('agentId: $agentId, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('executionType: $executionType, ')
          ..write('status: $status, ')
          ..write('summary: $summary, ')
          ..write('modelRef: $modelRef, ')
          ..write('toolRef: $toolRef, ')
          ..write('peerAgentId: $peerAgentId, ')
          ..write('errorDetail: $errorDetail, ')
          ..write('eventsJson: $eventsJson, ')
          ..write('startedAt: $startedAt, ')
          ..write('completedAt: $completedAt, ')
          ..write('durationMs: $durationMs, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $StudioPrefsTable extends StudioPrefs
    with TableInfo<$StudioPrefsTable, StudioPrefRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StudioPrefsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _workspaceIdMeta = const VerificationMeta(
    'workspaceId',
  );
  @override
  late final GeneratedColumn<String> workspaceId = GeneratedColumn<String>(
    'workspace_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _prefKeyMeta = const VerificationMeta(
    'prefKey',
  );
  @override
  late final GeneratedColumn<String> prefKey = GeneratedColumn<String>(
    'pref_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _prefValueMeta = const VerificationMeta(
    'prefValue',
  );
  @override
  late final GeneratedColumn<String> prefValue = GeneratedColumn<String>(
    'pref_value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [workspaceId, prefKey, prefValue];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'studio_prefs';
  @override
  VerificationContext validateIntegrity(
    Insertable<StudioPrefRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('workspace_id')) {
      context.handle(
        _workspaceIdMeta,
        workspaceId.isAcceptableOrUnknown(
          data['workspace_id']!,
          _workspaceIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_workspaceIdMeta);
    }
    if (data.containsKey('pref_key')) {
      context.handle(
        _prefKeyMeta,
        prefKey.isAcceptableOrUnknown(data['pref_key']!, _prefKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_prefKeyMeta);
    }
    if (data.containsKey('pref_value')) {
      context.handle(
        _prefValueMeta,
        prefValue.isAcceptableOrUnknown(data['pref_value']!, _prefValueMeta),
      );
    } else if (isInserting) {
      context.missing(_prefValueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {workspaceId, prefKey};
  @override
  StudioPrefRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StudioPrefRow(
      workspaceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}workspace_id'],
      )!,
      prefKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pref_key'],
      )!,
      prefValue: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pref_value'],
      )!,
    );
  }

  @override
  $StudioPrefsTable createAlias(String alias) {
    return $StudioPrefsTable(attachedDatabase, alias);
  }
}

class StudioPrefRow extends DataClass implements Insertable<StudioPrefRow> {
  final String workspaceId;
  final String prefKey;
  final String prefValue;
  const StudioPrefRow({
    required this.workspaceId,
    required this.prefKey,
    required this.prefValue,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['workspace_id'] = Variable<String>(workspaceId);
    map['pref_key'] = Variable<String>(prefKey);
    map['pref_value'] = Variable<String>(prefValue);
    return map;
  }

  StudioPrefsCompanion toCompanion(bool nullToAbsent) {
    return StudioPrefsCompanion(
      workspaceId: Value(workspaceId),
      prefKey: Value(prefKey),
      prefValue: Value(prefValue),
    );
  }

  factory StudioPrefRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StudioPrefRow(
      workspaceId: serializer.fromJson<String>(json['workspaceId']),
      prefKey: serializer.fromJson<String>(json['prefKey']),
      prefValue: serializer.fromJson<String>(json['prefValue']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'workspaceId': serializer.toJson<String>(workspaceId),
      'prefKey': serializer.toJson<String>(prefKey),
      'prefValue': serializer.toJson<String>(prefValue),
    };
  }

  StudioPrefRow copyWith({
    String? workspaceId,
    String? prefKey,
    String? prefValue,
  }) => StudioPrefRow(
    workspaceId: workspaceId ?? this.workspaceId,
    prefKey: prefKey ?? this.prefKey,
    prefValue: prefValue ?? this.prefValue,
  );
  StudioPrefRow copyWithCompanion(StudioPrefsCompanion data) {
    return StudioPrefRow(
      workspaceId: data.workspaceId.present
          ? data.workspaceId.value
          : this.workspaceId,
      prefKey: data.prefKey.present ? data.prefKey.value : this.prefKey,
      prefValue: data.prefValue.present ? data.prefValue.value : this.prefValue,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StudioPrefRow(')
          ..write('workspaceId: $workspaceId, ')
          ..write('prefKey: $prefKey, ')
          ..write('prefValue: $prefValue')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(workspaceId, prefKey, prefValue);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StudioPrefRow &&
          other.workspaceId == this.workspaceId &&
          other.prefKey == this.prefKey &&
          other.prefValue == this.prefValue);
}

class StudioPrefsCompanion extends UpdateCompanion<StudioPrefRow> {
  final Value<String> workspaceId;
  final Value<String> prefKey;
  final Value<String> prefValue;
  final Value<int> rowid;
  const StudioPrefsCompanion({
    this.workspaceId = const Value.absent(),
    this.prefKey = const Value.absent(),
    this.prefValue = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  StudioPrefsCompanion.insert({
    required String workspaceId,
    required String prefKey,
    required String prefValue,
    this.rowid = const Value.absent(),
  }) : workspaceId = Value(workspaceId),
       prefKey = Value(prefKey),
       prefValue = Value(prefValue);
  static Insertable<StudioPrefRow> custom({
    Expression<String>? workspaceId,
    Expression<String>? prefKey,
    Expression<String>? prefValue,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (workspaceId != null) 'workspace_id': workspaceId,
      if (prefKey != null) 'pref_key': prefKey,
      if (prefValue != null) 'pref_value': prefValue,
      if (rowid != null) 'rowid': rowid,
    });
  }

  StudioPrefsCompanion copyWith({
    Value<String>? workspaceId,
    Value<String>? prefKey,
    Value<String>? prefValue,
    Value<int>? rowid,
  }) {
    return StudioPrefsCompanion(
      workspaceId: workspaceId ?? this.workspaceId,
      prefKey: prefKey ?? this.prefKey,
      prefValue: prefValue ?? this.prefValue,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (workspaceId.present) {
      map['workspace_id'] = Variable<String>(workspaceId.value);
    }
    if (prefKey.present) {
      map['pref_key'] = Variable<String>(prefKey.value);
    }
    if (prefValue.present) {
      map['pref_value'] = Variable<String>(prefValue.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StudioPrefsCompanion(')
          ..write('workspaceId: $workspaceId, ')
          ..write('prefKey: $prefKey, ')
          ..write('prefValue: $prefValue, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ProviderConnectionsTable extends ProviderConnections
    with TableInfo<$ProviderConnectionsTable, ProviderConnectionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ProviderConnectionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _workspaceIdMeta = const VerificationMeta(
    'workspaceId',
  );
  @override
  late final GeneratedColumn<String> workspaceId = GeneratedColumn<String>(
    'workspace_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endpointUrlMeta = const VerificationMeta(
    'endpointUrl',
  );
  @override
  late final GeneratedColumn<String> endpointUrl = GeneratedColumn<String>(
    'endpoint_url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _apiKeyMeta = const VerificationMeta('apiKey');
  @override
  late final GeneratedColumn<String> apiKey = GeneratedColumn<String>(
    'api_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _requestTemplateMeta = const VerificationMeta(
    'requestTemplate',
  );
  @override
  late final GeneratedColumn<String> requestTemplate = GeneratedColumn<String>(
    'request_template',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _templateConfigJsonMeta =
      const VerificationMeta('templateConfigJson');
  @override
  late final GeneratedColumn<String> templateConfigJson =
      GeneratedColumn<String>(
        'template_config_json',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant(''),
      );
  static const VerificationMeta _isConnectedMeta = const VerificationMeta(
    'isConnected',
  );
  @override
  late final GeneratedColumn<bool> isConnected = GeneratedColumn<bool>(
    'is_connected',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_connected" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _lastVerifiedAtMeta = const VerificationMeta(
    'lastVerifiedAt',
  );
  @override
  late final GeneratedColumn<int> lastVerifiedAt = GeneratedColumn<int>(
    'last_verified_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastErrorMeta = const VerificationMeta(
    'lastError',
  );
  @override
  late final GeneratedColumn<String> lastError = GeneratedColumn<String>(
    'last_error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    workspaceId,
    kind,
    name,
    endpointUrl,
    apiKey,
    requestTemplate,
    templateConfigJson,
    isConnected,
    lastVerifiedAt,
    lastError,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'provider_connections';
  @override
  VerificationContext validateIntegrity(
    Insertable<ProviderConnectionRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('workspace_id')) {
      context.handle(
        _workspaceIdMeta,
        workspaceId.isAcceptableOrUnknown(
          data['workspace_id']!,
          _workspaceIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_workspaceIdMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('endpoint_url')) {
      context.handle(
        _endpointUrlMeta,
        endpointUrl.isAcceptableOrUnknown(
          data['endpoint_url']!,
          _endpointUrlMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_endpointUrlMeta);
    }
    if (data.containsKey('api_key')) {
      context.handle(
        _apiKeyMeta,
        apiKey.isAcceptableOrUnknown(data['api_key']!, _apiKeyMeta),
      );
    }
    if (data.containsKey('request_template')) {
      context.handle(
        _requestTemplateMeta,
        requestTemplate.isAcceptableOrUnknown(
          data['request_template']!,
          _requestTemplateMeta,
        ),
      );
    }
    if (data.containsKey('template_config_json')) {
      context.handle(
        _templateConfigJsonMeta,
        templateConfigJson.isAcceptableOrUnknown(
          data['template_config_json']!,
          _templateConfigJsonMeta,
        ),
      );
    }
    if (data.containsKey('is_connected')) {
      context.handle(
        _isConnectedMeta,
        isConnected.isAcceptableOrUnknown(
          data['is_connected']!,
          _isConnectedMeta,
        ),
      );
    }
    if (data.containsKey('last_verified_at')) {
      context.handle(
        _lastVerifiedAtMeta,
        lastVerifiedAt.isAcceptableOrUnknown(
          data['last_verified_at']!,
          _lastVerifiedAtMeta,
        ),
      );
    }
    if (data.containsKey('last_error')) {
      context.handle(
        _lastErrorMeta,
        lastError.isAcceptableOrUnknown(data['last_error']!, _lastErrorMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ProviderConnectionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ProviderConnectionRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      workspaceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}workspace_id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      endpointUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}endpoint_url'],
      )!,
      apiKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}api_key'],
      )!,
      requestTemplate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}request_template'],
      ),
      templateConfigJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}template_config_json'],
      )!,
      isConnected: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_connected'],
      )!,
      lastVerifiedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_verified_at'],
      ),
      lastError: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_error'],
      ),
    );
  }

  @override
  $ProviderConnectionsTable createAlias(String alias) {
    return $ProviderConnectionsTable(attachedDatabase, alias);
  }
}

class ProviderConnectionRow extends DataClass
    implements Insertable<ProviderConnectionRow> {
  final String id;
  final String workspaceId;
  final String kind;
  final String name;
  final String endpointUrl;
  final String apiKey;
  final String? requestTemplate;
  final String templateConfigJson;
  final bool isConnected;
  final int? lastVerifiedAt;
  final String? lastError;
  const ProviderConnectionRow({
    required this.id,
    required this.workspaceId,
    required this.kind,
    required this.name,
    required this.endpointUrl,
    required this.apiKey,
    this.requestTemplate,
    required this.templateConfigJson,
    required this.isConnected,
    this.lastVerifiedAt,
    this.lastError,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['workspace_id'] = Variable<String>(workspaceId);
    map['kind'] = Variable<String>(kind);
    map['name'] = Variable<String>(name);
    map['endpoint_url'] = Variable<String>(endpointUrl);
    map['api_key'] = Variable<String>(apiKey);
    if (!nullToAbsent || requestTemplate != null) {
      map['request_template'] = Variable<String>(requestTemplate);
    }
    map['template_config_json'] = Variable<String>(templateConfigJson);
    map['is_connected'] = Variable<bool>(isConnected);
    if (!nullToAbsent || lastVerifiedAt != null) {
      map['last_verified_at'] = Variable<int>(lastVerifiedAt);
    }
    if (!nullToAbsent || lastError != null) {
      map['last_error'] = Variable<String>(lastError);
    }
    return map;
  }

  ProviderConnectionsCompanion toCompanion(bool nullToAbsent) {
    return ProviderConnectionsCompanion(
      id: Value(id),
      workspaceId: Value(workspaceId),
      kind: Value(kind),
      name: Value(name),
      endpointUrl: Value(endpointUrl),
      apiKey: Value(apiKey),
      requestTemplate: requestTemplate == null && nullToAbsent
          ? const Value.absent()
          : Value(requestTemplate),
      templateConfigJson: Value(templateConfigJson),
      isConnected: Value(isConnected),
      lastVerifiedAt: lastVerifiedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastVerifiedAt),
      lastError: lastError == null && nullToAbsent
          ? const Value.absent()
          : Value(lastError),
    );
  }

  factory ProviderConnectionRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ProviderConnectionRow(
      id: serializer.fromJson<String>(json['id']),
      workspaceId: serializer.fromJson<String>(json['workspaceId']),
      kind: serializer.fromJson<String>(json['kind']),
      name: serializer.fromJson<String>(json['name']),
      endpointUrl: serializer.fromJson<String>(json['endpointUrl']),
      apiKey: serializer.fromJson<String>(json['apiKey']),
      requestTemplate: serializer.fromJson<String?>(json['requestTemplate']),
      templateConfigJson: serializer.fromJson<String>(
        json['templateConfigJson'],
      ),
      isConnected: serializer.fromJson<bool>(json['isConnected']),
      lastVerifiedAt: serializer.fromJson<int?>(json['lastVerifiedAt']),
      lastError: serializer.fromJson<String?>(json['lastError']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'workspaceId': serializer.toJson<String>(workspaceId),
      'kind': serializer.toJson<String>(kind),
      'name': serializer.toJson<String>(name),
      'endpointUrl': serializer.toJson<String>(endpointUrl),
      'apiKey': serializer.toJson<String>(apiKey),
      'requestTemplate': serializer.toJson<String?>(requestTemplate),
      'templateConfigJson': serializer.toJson<String>(templateConfigJson),
      'isConnected': serializer.toJson<bool>(isConnected),
      'lastVerifiedAt': serializer.toJson<int?>(lastVerifiedAt),
      'lastError': serializer.toJson<String?>(lastError),
    };
  }

  ProviderConnectionRow copyWith({
    String? id,
    String? workspaceId,
    String? kind,
    String? name,
    String? endpointUrl,
    String? apiKey,
    Value<String?> requestTemplate = const Value.absent(),
    String? templateConfigJson,
    bool? isConnected,
    Value<int?> lastVerifiedAt = const Value.absent(),
    Value<String?> lastError = const Value.absent(),
  }) => ProviderConnectionRow(
    id: id ?? this.id,
    workspaceId: workspaceId ?? this.workspaceId,
    kind: kind ?? this.kind,
    name: name ?? this.name,
    endpointUrl: endpointUrl ?? this.endpointUrl,
    apiKey: apiKey ?? this.apiKey,
    requestTemplate: requestTemplate.present
        ? requestTemplate.value
        : this.requestTemplate,
    templateConfigJson: templateConfigJson ?? this.templateConfigJson,
    isConnected: isConnected ?? this.isConnected,
    lastVerifiedAt: lastVerifiedAt.present
        ? lastVerifiedAt.value
        : this.lastVerifiedAt,
    lastError: lastError.present ? lastError.value : this.lastError,
  );
  ProviderConnectionRow copyWithCompanion(ProviderConnectionsCompanion data) {
    return ProviderConnectionRow(
      id: data.id.present ? data.id.value : this.id,
      workspaceId: data.workspaceId.present
          ? data.workspaceId.value
          : this.workspaceId,
      kind: data.kind.present ? data.kind.value : this.kind,
      name: data.name.present ? data.name.value : this.name,
      endpointUrl: data.endpointUrl.present
          ? data.endpointUrl.value
          : this.endpointUrl,
      apiKey: data.apiKey.present ? data.apiKey.value : this.apiKey,
      requestTemplate: data.requestTemplate.present
          ? data.requestTemplate.value
          : this.requestTemplate,
      templateConfigJson: data.templateConfigJson.present
          ? data.templateConfigJson.value
          : this.templateConfigJson,
      isConnected: data.isConnected.present
          ? data.isConnected.value
          : this.isConnected,
      lastVerifiedAt: data.lastVerifiedAt.present
          ? data.lastVerifiedAt.value
          : this.lastVerifiedAt,
      lastError: data.lastError.present ? data.lastError.value : this.lastError,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ProviderConnectionRow(')
          ..write('id: $id, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('kind: $kind, ')
          ..write('name: $name, ')
          ..write('endpointUrl: $endpointUrl, ')
          ..write('apiKey: $apiKey, ')
          ..write('requestTemplate: $requestTemplate, ')
          ..write('templateConfigJson: $templateConfigJson, ')
          ..write('isConnected: $isConnected, ')
          ..write('lastVerifiedAt: $lastVerifiedAt, ')
          ..write('lastError: $lastError')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    workspaceId,
    kind,
    name,
    endpointUrl,
    apiKey,
    requestTemplate,
    templateConfigJson,
    isConnected,
    lastVerifiedAt,
    lastError,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ProviderConnectionRow &&
          other.id == this.id &&
          other.workspaceId == this.workspaceId &&
          other.kind == this.kind &&
          other.name == this.name &&
          other.endpointUrl == this.endpointUrl &&
          other.apiKey == this.apiKey &&
          other.requestTemplate == this.requestTemplate &&
          other.templateConfigJson == this.templateConfigJson &&
          other.isConnected == this.isConnected &&
          other.lastVerifiedAt == this.lastVerifiedAt &&
          other.lastError == this.lastError);
}

class ProviderConnectionsCompanion
    extends UpdateCompanion<ProviderConnectionRow> {
  final Value<String> id;
  final Value<String> workspaceId;
  final Value<String> kind;
  final Value<String> name;
  final Value<String> endpointUrl;
  final Value<String> apiKey;
  final Value<String?> requestTemplate;
  final Value<String> templateConfigJson;
  final Value<bool> isConnected;
  final Value<int?> lastVerifiedAt;
  final Value<String?> lastError;
  final Value<int> rowid;
  const ProviderConnectionsCompanion({
    this.id = const Value.absent(),
    this.workspaceId = const Value.absent(),
    this.kind = const Value.absent(),
    this.name = const Value.absent(),
    this.endpointUrl = const Value.absent(),
    this.apiKey = const Value.absent(),
    this.requestTemplate = const Value.absent(),
    this.templateConfigJson = const Value.absent(),
    this.isConnected = const Value.absent(),
    this.lastVerifiedAt = const Value.absent(),
    this.lastError = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ProviderConnectionsCompanion.insert({
    required String id,
    required String workspaceId,
    required String kind,
    required String name,
    required String endpointUrl,
    this.apiKey = const Value.absent(),
    this.requestTemplate = const Value.absent(),
    this.templateConfigJson = const Value.absent(),
    this.isConnected = const Value.absent(),
    this.lastVerifiedAt = const Value.absent(),
    this.lastError = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       workspaceId = Value(workspaceId),
       kind = Value(kind),
       name = Value(name),
       endpointUrl = Value(endpointUrl);
  static Insertable<ProviderConnectionRow> custom({
    Expression<String>? id,
    Expression<String>? workspaceId,
    Expression<String>? kind,
    Expression<String>? name,
    Expression<String>? endpointUrl,
    Expression<String>? apiKey,
    Expression<String>? requestTemplate,
    Expression<String>? templateConfigJson,
    Expression<bool>? isConnected,
    Expression<int>? lastVerifiedAt,
    Expression<String>? lastError,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (workspaceId != null) 'workspace_id': workspaceId,
      if (kind != null) 'kind': kind,
      if (name != null) 'name': name,
      if (endpointUrl != null) 'endpoint_url': endpointUrl,
      if (apiKey != null) 'api_key': apiKey,
      if (requestTemplate != null) 'request_template': requestTemplate,
      if (templateConfigJson != null)
        'template_config_json': templateConfigJson,
      if (isConnected != null) 'is_connected': isConnected,
      if (lastVerifiedAt != null) 'last_verified_at': lastVerifiedAt,
      if (lastError != null) 'last_error': lastError,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ProviderConnectionsCompanion copyWith({
    Value<String>? id,
    Value<String>? workspaceId,
    Value<String>? kind,
    Value<String>? name,
    Value<String>? endpointUrl,
    Value<String>? apiKey,
    Value<String?>? requestTemplate,
    Value<String>? templateConfigJson,
    Value<bool>? isConnected,
    Value<int?>? lastVerifiedAt,
    Value<String?>? lastError,
    Value<int>? rowid,
  }) {
    return ProviderConnectionsCompanion(
      id: id ?? this.id,
      workspaceId: workspaceId ?? this.workspaceId,
      kind: kind ?? this.kind,
      name: name ?? this.name,
      endpointUrl: endpointUrl ?? this.endpointUrl,
      apiKey: apiKey ?? this.apiKey,
      requestTemplate: requestTemplate ?? this.requestTemplate,
      templateConfigJson: templateConfigJson ?? this.templateConfigJson,
      isConnected: isConnected ?? this.isConnected,
      lastVerifiedAt: lastVerifiedAt ?? this.lastVerifiedAt,
      lastError: lastError ?? this.lastError,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (workspaceId.present) {
      map['workspace_id'] = Variable<String>(workspaceId.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (endpointUrl.present) {
      map['endpoint_url'] = Variable<String>(endpointUrl.value);
    }
    if (apiKey.present) {
      map['api_key'] = Variable<String>(apiKey.value);
    }
    if (requestTemplate.present) {
      map['request_template'] = Variable<String>(requestTemplate.value);
    }
    if (templateConfigJson.present) {
      map['template_config_json'] = Variable<String>(templateConfigJson.value);
    }
    if (isConnected.present) {
      map['is_connected'] = Variable<bool>(isConnected.value);
    }
    if (lastVerifiedAt.present) {
      map['last_verified_at'] = Variable<int>(lastVerifiedAt.value);
    }
    if (lastError.present) {
      map['last_error'] = Variable<String>(lastError.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ProviderConnectionsCompanion(')
          ..write('id: $id, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('kind: $kind, ')
          ..write('name: $name, ')
          ..write('endpointUrl: $endpointUrl, ')
          ..write('apiKey: $apiKey, ')
          ..write('requestTemplate: $requestTemplate, ')
          ..write('templateConfigJson: $templateConfigJson, ')
          ..write('isConnected: $isConnected, ')
          ..write('lastVerifiedAt: $lastVerifiedAt, ')
          ..write('lastError: $lastError, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $WorkspaceModelsTable extends WorkspaceModels
    with TableInfo<$WorkspaceModelsTable, WorkspaceModelRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $WorkspaceModelsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _workspaceIdMeta = const VerificationMeta(
    'workspaceId',
  );
  @override
  late final GeneratedColumn<String> workspaceId = GeneratedColumn<String>(
    'workspace_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modelIdentifierMeta = const VerificationMeta(
    'modelIdentifier',
  );
  @override
  late final GeneratedColumn<String> modelIdentifier = GeneratedColumn<String>(
    'model_identifier',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _variantMeta = const VerificationMeta(
    'variant',
  );
  @override
  late final GeneratedColumn<String> variant = GeneratedColumn<String>(
    'variant',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _categoryMeta = const VerificationMeta(
    'category',
  );
  @override
  late final GeneratedColumn<String> category = GeneratedColumn<String>(
    'category',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _formatMeta = const VerificationMeta('format');
  @override
  late final GeneratedColumn<String> format = GeneratedColumn<String>(
    'format',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _quantizationMeta = const VerificationMeta(
    'quantization',
  );
  @override
  late final GeneratedColumn<String> quantization = GeneratedColumn<String>(
    'quantization',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _providerConnectionIdMeta =
      const VerificationMeta('providerConnectionId');
  @override
  late final GeneratedColumn<String> providerConnectionId =
      GeneratedColumn<String>(
        'provider_connection_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _sourceRepoMeta = const VerificationMeta(
    'sourceRepo',
  );
  @override
  late final GeneratedColumn<String> sourceRepo = GeneratedColumn<String>(
    'source_repo',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  @override
  late final GeneratedColumn<String> revision = GeneratedColumn<String>(
    'revision',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _architectureMeta = const VerificationMeta(
    'architecture',
  );
  @override
  late final GeneratedColumn<String> architecture = GeneratedColumn<String>(
    'architecture',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _parameterCountMeta = const VerificationMeta(
    'parameterCount',
  );
  @override
  late final GeneratedColumn<String> parameterCount = GeneratedColumn<String>(
    'parameter_count',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _licenseMeta = const VerificationMeta(
    'license',
  );
  @override
  late final GeneratedColumn<String> license = GeneratedColumn<String>(
    'license',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _localPathMeta = const VerificationMeta(
    'localPath',
  );
  @override
  late final GeneratedColumn<String> localPath = GeneratedColumn<String>(
    'local_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _manifestJsonMeta = const VerificationMeta(
    'manifestJson',
  );
  @override
  late final GeneratedColumn<String> manifestJson = GeneratedColumn<String>(
    'manifest_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _validationStatusMeta = const VerificationMeta(
    'validationStatus',
  );
  @override
  late final GeneratedColumn<String> validationStatus = GeneratedColumn<String>(
    'validation_status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('registered'),
  );
  static const VerificationMeta _validationNotesMeta = const VerificationMeta(
    'validationNotes',
  );
  @override
  late final GeneratedColumn<String> validationNotes = GeneratedColumn<String>(
    'validation_notes',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _inferenceStatusMeta = const VerificationMeta(
    'inferenceStatus',
  );
  @override
  late final GeneratedColumn<String> inferenceStatus = GeneratedColumn<String>(
    'inference_status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('not_configured'),
  );
  static const VerificationMeta _inferenceNotesMeta = const VerificationMeta(
    'inferenceNotes',
  );
  @override
  late final GeneratedColumn<String> inferenceNotes = GeneratedColumn<String>(
    'inference_notes',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _capabilitiesJsonMeta = const VerificationMeta(
    'capabilitiesJson',
  );
  @override
  late final GeneratedColumn<String> capabilitiesJson = GeneratedColumn<String>(
    'capabilities_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _metadataVerifiedMeta = const VerificationMeta(
    'metadataVerified',
  );
  @override
  late final GeneratedColumn<bool> metadataVerified = GeneratedColumn<bool>(
    'metadata_verified',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("metadata_verified" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _sizeBytesMeta = const VerificationMeta(
    'sizeBytes',
  );
  @override
  late final GeneratedColumn<int> sizeBytes = GeneratedColumn<int>(
    'size_bytes',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _checksumSha256Meta = const VerificationMeta(
    'checksumSha256',
  );
  @override
  late final GeneratedColumn<String> checksumSha256 = GeneratedColumn<String>(
    'checksum_sha256',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    workspaceId,
    name,
    modelIdentifier,
    variant,
    category,
    source,
    format,
    quantization,
    providerConnectionId,
    sourceRepo,
    revision,
    architecture,
    parameterCount,
    license,
    localPath,
    manifestJson,
    validationStatus,
    validationNotes,
    inferenceStatus,
    inferenceNotes,
    capabilitiesJson,
    metadataVerified,
    sizeBytes,
    checksumSha256,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'workspace_models';
  @override
  VerificationContext validateIntegrity(
    Insertable<WorkspaceModelRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('workspace_id')) {
      context.handle(
        _workspaceIdMeta,
        workspaceId.isAcceptableOrUnknown(
          data['workspace_id']!,
          _workspaceIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_workspaceIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('model_identifier')) {
      context.handle(
        _modelIdentifierMeta,
        modelIdentifier.isAcceptableOrUnknown(
          data['model_identifier']!,
          _modelIdentifierMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_modelIdentifierMeta);
    }
    if (data.containsKey('variant')) {
      context.handle(
        _variantMeta,
        variant.isAcceptableOrUnknown(data['variant']!, _variantMeta),
      );
    }
    if (data.containsKey('category')) {
      context.handle(
        _categoryMeta,
        category.isAcceptableOrUnknown(data['category']!, _categoryMeta),
      );
    } else if (isInserting) {
      context.missing(_categoryMeta);
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceMeta);
    }
    if (data.containsKey('format')) {
      context.handle(
        _formatMeta,
        format.isAcceptableOrUnknown(data['format']!, _formatMeta),
      );
    } else if (isInserting) {
      context.missing(_formatMeta);
    }
    if (data.containsKey('quantization')) {
      context.handle(
        _quantizationMeta,
        quantization.isAcceptableOrUnknown(
          data['quantization']!,
          _quantizationMeta,
        ),
      );
    }
    if (data.containsKey('provider_connection_id')) {
      context.handle(
        _providerConnectionIdMeta,
        providerConnectionId.isAcceptableOrUnknown(
          data['provider_connection_id']!,
          _providerConnectionIdMeta,
        ),
      );
    }
    if (data.containsKey('source_repo')) {
      context.handle(
        _sourceRepoMeta,
        sourceRepo.isAcceptableOrUnknown(data['source_repo']!, _sourceRepoMeta),
      );
    }
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    }
    if (data.containsKey('architecture')) {
      context.handle(
        _architectureMeta,
        architecture.isAcceptableOrUnknown(
          data['architecture']!,
          _architectureMeta,
        ),
      );
    }
    if (data.containsKey('parameter_count')) {
      context.handle(
        _parameterCountMeta,
        parameterCount.isAcceptableOrUnknown(
          data['parameter_count']!,
          _parameterCountMeta,
        ),
      );
    }
    if (data.containsKey('license')) {
      context.handle(
        _licenseMeta,
        license.isAcceptableOrUnknown(data['license']!, _licenseMeta),
      );
    }
    if (data.containsKey('local_path')) {
      context.handle(
        _localPathMeta,
        localPath.isAcceptableOrUnknown(data['local_path']!, _localPathMeta),
      );
    }
    if (data.containsKey('manifest_json')) {
      context.handle(
        _manifestJsonMeta,
        manifestJson.isAcceptableOrUnknown(
          data['manifest_json']!,
          _manifestJsonMeta,
        ),
      );
    }
    if (data.containsKey('validation_status')) {
      context.handle(
        _validationStatusMeta,
        validationStatus.isAcceptableOrUnknown(
          data['validation_status']!,
          _validationStatusMeta,
        ),
      );
    }
    if (data.containsKey('validation_notes')) {
      context.handle(
        _validationNotesMeta,
        validationNotes.isAcceptableOrUnknown(
          data['validation_notes']!,
          _validationNotesMeta,
        ),
      );
    }
    if (data.containsKey('inference_status')) {
      context.handle(
        _inferenceStatusMeta,
        inferenceStatus.isAcceptableOrUnknown(
          data['inference_status']!,
          _inferenceStatusMeta,
        ),
      );
    }
    if (data.containsKey('inference_notes')) {
      context.handle(
        _inferenceNotesMeta,
        inferenceNotes.isAcceptableOrUnknown(
          data['inference_notes']!,
          _inferenceNotesMeta,
        ),
      );
    }
    if (data.containsKey('capabilities_json')) {
      context.handle(
        _capabilitiesJsonMeta,
        capabilitiesJson.isAcceptableOrUnknown(
          data['capabilities_json']!,
          _capabilitiesJsonMeta,
        ),
      );
    }
    if (data.containsKey('metadata_verified')) {
      context.handle(
        _metadataVerifiedMeta,
        metadataVerified.isAcceptableOrUnknown(
          data['metadata_verified']!,
          _metadataVerifiedMeta,
        ),
      );
    }
    if (data.containsKey('size_bytes')) {
      context.handle(
        _sizeBytesMeta,
        sizeBytes.isAcceptableOrUnknown(data['size_bytes']!, _sizeBytesMeta),
      );
    }
    if (data.containsKey('checksum_sha256')) {
      context.handle(
        _checksumSha256Meta,
        checksumSha256.isAcceptableOrUnknown(
          data['checksum_sha256']!,
          _checksumSha256Meta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  WorkspaceModelRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return WorkspaceModelRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      workspaceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}workspace_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      modelIdentifier: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model_identifier'],
      )!,
      variant: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}variant'],
      )!,
      category: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      format: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}format'],
      )!,
      quantization: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}quantization'],
      )!,
      providerConnectionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}provider_connection_id'],
      ),
      sourceRepo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_repo'],
      )!,
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}revision'],
      )!,
      architecture: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}architecture'],
      )!,
      parameterCount: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}parameter_count'],
      )!,
      license: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}license'],
      )!,
      localPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_path'],
      )!,
      manifestJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}manifest_json'],
      )!,
      validationStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}validation_status'],
      )!,
      validationNotes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}validation_notes'],
      )!,
      inferenceStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}inference_status'],
      )!,
      inferenceNotes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}inference_notes'],
      )!,
      capabilitiesJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}capabilities_json'],
      )!,
      metadataVerified: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}metadata_verified'],
      )!,
      sizeBytes: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}size_bytes'],
      ),
      checksumSha256: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}checksum_sha256'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $WorkspaceModelsTable createAlias(String alias) {
    return $WorkspaceModelsTable(attachedDatabase, alias);
  }
}

class WorkspaceModelRow extends DataClass
    implements Insertable<WorkspaceModelRow> {
  final String id;
  final String workspaceId;
  final String name;
  final String modelIdentifier;
  final String variant;
  final String category;
  final String source;
  final String format;
  final String quantization;
  final String? providerConnectionId;
  final String sourceRepo;
  final String revision;
  final String architecture;
  final String parameterCount;
  final String license;
  final String localPath;
  final String manifestJson;
  final String validationStatus;
  final String validationNotes;
  final String inferenceStatus;
  final String inferenceNotes;
  final String capabilitiesJson;
  final bool metadataVerified;
  final int? sizeBytes;
  final String checksumSha256;
  final int createdAt;
  const WorkspaceModelRow({
    required this.id,
    required this.workspaceId,
    required this.name,
    required this.modelIdentifier,
    required this.variant,
    required this.category,
    required this.source,
    required this.format,
    required this.quantization,
    this.providerConnectionId,
    required this.sourceRepo,
    required this.revision,
    required this.architecture,
    required this.parameterCount,
    required this.license,
    required this.localPath,
    required this.manifestJson,
    required this.validationStatus,
    required this.validationNotes,
    required this.inferenceStatus,
    required this.inferenceNotes,
    required this.capabilitiesJson,
    required this.metadataVerified,
    this.sizeBytes,
    required this.checksumSha256,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['workspace_id'] = Variable<String>(workspaceId);
    map['name'] = Variable<String>(name);
    map['model_identifier'] = Variable<String>(modelIdentifier);
    map['variant'] = Variable<String>(variant);
    map['category'] = Variable<String>(category);
    map['source'] = Variable<String>(source);
    map['format'] = Variable<String>(format);
    map['quantization'] = Variable<String>(quantization);
    if (!nullToAbsent || providerConnectionId != null) {
      map['provider_connection_id'] = Variable<String>(providerConnectionId);
    }
    map['source_repo'] = Variable<String>(sourceRepo);
    map['revision'] = Variable<String>(revision);
    map['architecture'] = Variable<String>(architecture);
    map['parameter_count'] = Variable<String>(parameterCount);
    map['license'] = Variable<String>(license);
    map['local_path'] = Variable<String>(localPath);
    map['manifest_json'] = Variable<String>(manifestJson);
    map['validation_status'] = Variable<String>(validationStatus);
    map['validation_notes'] = Variable<String>(validationNotes);
    map['inference_status'] = Variable<String>(inferenceStatus);
    map['inference_notes'] = Variable<String>(inferenceNotes);
    map['capabilities_json'] = Variable<String>(capabilitiesJson);
    map['metadata_verified'] = Variable<bool>(metadataVerified);
    if (!nullToAbsent || sizeBytes != null) {
      map['size_bytes'] = Variable<int>(sizeBytes);
    }
    map['checksum_sha256'] = Variable<String>(checksumSha256);
    map['created_at'] = Variable<int>(createdAt);
    return map;
  }

  WorkspaceModelsCompanion toCompanion(bool nullToAbsent) {
    return WorkspaceModelsCompanion(
      id: Value(id),
      workspaceId: Value(workspaceId),
      name: Value(name),
      modelIdentifier: Value(modelIdentifier),
      variant: Value(variant),
      category: Value(category),
      source: Value(source),
      format: Value(format),
      quantization: Value(quantization),
      providerConnectionId: providerConnectionId == null && nullToAbsent
          ? const Value.absent()
          : Value(providerConnectionId),
      sourceRepo: Value(sourceRepo),
      revision: Value(revision),
      architecture: Value(architecture),
      parameterCount: Value(parameterCount),
      license: Value(license),
      localPath: Value(localPath),
      manifestJson: Value(manifestJson),
      validationStatus: Value(validationStatus),
      validationNotes: Value(validationNotes),
      inferenceStatus: Value(inferenceStatus),
      inferenceNotes: Value(inferenceNotes),
      capabilitiesJson: Value(capabilitiesJson),
      metadataVerified: Value(metadataVerified),
      sizeBytes: sizeBytes == null && nullToAbsent
          ? const Value.absent()
          : Value(sizeBytes),
      checksumSha256: Value(checksumSha256),
      createdAt: Value(createdAt),
    );
  }

  factory WorkspaceModelRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return WorkspaceModelRow(
      id: serializer.fromJson<String>(json['id']),
      workspaceId: serializer.fromJson<String>(json['workspaceId']),
      name: serializer.fromJson<String>(json['name']),
      modelIdentifier: serializer.fromJson<String>(json['modelIdentifier']),
      variant: serializer.fromJson<String>(json['variant']),
      category: serializer.fromJson<String>(json['category']),
      source: serializer.fromJson<String>(json['source']),
      format: serializer.fromJson<String>(json['format']),
      quantization: serializer.fromJson<String>(json['quantization']),
      providerConnectionId: serializer.fromJson<String?>(
        json['providerConnectionId'],
      ),
      sourceRepo: serializer.fromJson<String>(json['sourceRepo']),
      revision: serializer.fromJson<String>(json['revision']),
      architecture: serializer.fromJson<String>(json['architecture']),
      parameterCount: serializer.fromJson<String>(json['parameterCount']),
      license: serializer.fromJson<String>(json['license']),
      localPath: serializer.fromJson<String>(json['localPath']),
      manifestJson: serializer.fromJson<String>(json['manifestJson']),
      validationStatus: serializer.fromJson<String>(json['validationStatus']),
      validationNotes: serializer.fromJson<String>(json['validationNotes']),
      inferenceStatus: serializer.fromJson<String>(json['inferenceStatus']),
      inferenceNotes: serializer.fromJson<String>(json['inferenceNotes']),
      capabilitiesJson: serializer.fromJson<String>(json['capabilitiesJson']),
      metadataVerified: serializer.fromJson<bool>(json['metadataVerified']),
      sizeBytes: serializer.fromJson<int?>(json['sizeBytes']),
      checksumSha256: serializer.fromJson<String>(json['checksumSha256']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'workspaceId': serializer.toJson<String>(workspaceId),
      'name': serializer.toJson<String>(name),
      'modelIdentifier': serializer.toJson<String>(modelIdentifier),
      'variant': serializer.toJson<String>(variant),
      'category': serializer.toJson<String>(category),
      'source': serializer.toJson<String>(source),
      'format': serializer.toJson<String>(format),
      'quantization': serializer.toJson<String>(quantization),
      'providerConnectionId': serializer.toJson<String?>(providerConnectionId),
      'sourceRepo': serializer.toJson<String>(sourceRepo),
      'revision': serializer.toJson<String>(revision),
      'architecture': serializer.toJson<String>(architecture),
      'parameterCount': serializer.toJson<String>(parameterCount),
      'license': serializer.toJson<String>(license),
      'localPath': serializer.toJson<String>(localPath),
      'manifestJson': serializer.toJson<String>(manifestJson),
      'validationStatus': serializer.toJson<String>(validationStatus),
      'validationNotes': serializer.toJson<String>(validationNotes),
      'inferenceStatus': serializer.toJson<String>(inferenceStatus),
      'inferenceNotes': serializer.toJson<String>(inferenceNotes),
      'capabilitiesJson': serializer.toJson<String>(capabilitiesJson),
      'metadataVerified': serializer.toJson<bool>(metadataVerified),
      'sizeBytes': serializer.toJson<int?>(sizeBytes),
      'checksumSha256': serializer.toJson<String>(checksumSha256),
      'createdAt': serializer.toJson<int>(createdAt),
    };
  }

  WorkspaceModelRow copyWith({
    String? id,
    String? workspaceId,
    String? name,
    String? modelIdentifier,
    String? variant,
    String? category,
    String? source,
    String? format,
    String? quantization,
    Value<String?> providerConnectionId = const Value.absent(),
    String? sourceRepo,
    String? revision,
    String? architecture,
    String? parameterCount,
    String? license,
    String? localPath,
    String? manifestJson,
    String? validationStatus,
    String? validationNotes,
    String? inferenceStatus,
    String? inferenceNotes,
    String? capabilitiesJson,
    bool? metadataVerified,
    Value<int?> sizeBytes = const Value.absent(),
    String? checksumSha256,
    int? createdAt,
  }) => WorkspaceModelRow(
    id: id ?? this.id,
    workspaceId: workspaceId ?? this.workspaceId,
    name: name ?? this.name,
    modelIdentifier: modelIdentifier ?? this.modelIdentifier,
    variant: variant ?? this.variant,
    category: category ?? this.category,
    source: source ?? this.source,
    format: format ?? this.format,
    quantization: quantization ?? this.quantization,
    providerConnectionId: providerConnectionId.present
        ? providerConnectionId.value
        : this.providerConnectionId,
    sourceRepo: sourceRepo ?? this.sourceRepo,
    revision: revision ?? this.revision,
    architecture: architecture ?? this.architecture,
    parameterCount: parameterCount ?? this.parameterCount,
    license: license ?? this.license,
    localPath: localPath ?? this.localPath,
    manifestJson: manifestJson ?? this.manifestJson,
    validationStatus: validationStatus ?? this.validationStatus,
    validationNotes: validationNotes ?? this.validationNotes,
    inferenceStatus: inferenceStatus ?? this.inferenceStatus,
    inferenceNotes: inferenceNotes ?? this.inferenceNotes,
    capabilitiesJson: capabilitiesJson ?? this.capabilitiesJson,
    metadataVerified: metadataVerified ?? this.metadataVerified,
    sizeBytes: sizeBytes.present ? sizeBytes.value : this.sizeBytes,
    checksumSha256: checksumSha256 ?? this.checksumSha256,
    createdAt: createdAt ?? this.createdAt,
  );
  WorkspaceModelRow copyWithCompanion(WorkspaceModelsCompanion data) {
    return WorkspaceModelRow(
      id: data.id.present ? data.id.value : this.id,
      workspaceId: data.workspaceId.present
          ? data.workspaceId.value
          : this.workspaceId,
      name: data.name.present ? data.name.value : this.name,
      modelIdentifier: data.modelIdentifier.present
          ? data.modelIdentifier.value
          : this.modelIdentifier,
      variant: data.variant.present ? data.variant.value : this.variant,
      category: data.category.present ? data.category.value : this.category,
      source: data.source.present ? data.source.value : this.source,
      format: data.format.present ? data.format.value : this.format,
      quantization: data.quantization.present
          ? data.quantization.value
          : this.quantization,
      providerConnectionId: data.providerConnectionId.present
          ? data.providerConnectionId.value
          : this.providerConnectionId,
      sourceRepo: data.sourceRepo.present
          ? data.sourceRepo.value
          : this.sourceRepo,
      revision: data.revision.present ? data.revision.value : this.revision,
      architecture: data.architecture.present
          ? data.architecture.value
          : this.architecture,
      parameterCount: data.parameterCount.present
          ? data.parameterCount.value
          : this.parameterCount,
      license: data.license.present ? data.license.value : this.license,
      localPath: data.localPath.present ? data.localPath.value : this.localPath,
      manifestJson: data.manifestJson.present
          ? data.manifestJson.value
          : this.manifestJson,
      validationStatus: data.validationStatus.present
          ? data.validationStatus.value
          : this.validationStatus,
      validationNotes: data.validationNotes.present
          ? data.validationNotes.value
          : this.validationNotes,
      inferenceStatus: data.inferenceStatus.present
          ? data.inferenceStatus.value
          : this.inferenceStatus,
      inferenceNotes: data.inferenceNotes.present
          ? data.inferenceNotes.value
          : this.inferenceNotes,
      capabilitiesJson: data.capabilitiesJson.present
          ? data.capabilitiesJson.value
          : this.capabilitiesJson,
      metadataVerified: data.metadataVerified.present
          ? data.metadataVerified.value
          : this.metadataVerified,
      sizeBytes: data.sizeBytes.present ? data.sizeBytes.value : this.sizeBytes,
      checksumSha256: data.checksumSha256.present
          ? data.checksumSha256.value
          : this.checksumSha256,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('WorkspaceModelRow(')
          ..write('id: $id, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('name: $name, ')
          ..write('modelIdentifier: $modelIdentifier, ')
          ..write('variant: $variant, ')
          ..write('category: $category, ')
          ..write('source: $source, ')
          ..write('format: $format, ')
          ..write('quantization: $quantization, ')
          ..write('providerConnectionId: $providerConnectionId, ')
          ..write('sourceRepo: $sourceRepo, ')
          ..write('revision: $revision, ')
          ..write('architecture: $architecture, ')
          ..write('parameterCount: $parameterCount, ')
          ..write('license: $license, ')
          ..write('localPath: $localPath, ')
          ..write('manifestJson: $manifestJson, ')
          ..write('validationStatus: $validationStatus, ')
          ..write('validationNotes: $validationNotes, ')
          ..write('inferenceStatus: $inferenceStatus, ')
          ..write('inferenceNotes: $inferenceNotes, ')
          ..write('capabilitiesJson: $capabilitiesJson, ')
          ..write('metadataVerified: $metadataVerified, ')
          ..write('sizeBytes: $sizeBytes, ')
          ..write('checksumSha256: $checksumSha256, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    workspaceId,
    name,
    modelIdentifier,
    variant,
    category,
    source,
    format,
    quantization,
    providerConnectionId,
    sourceRepo,
    revision,
    architecture,
    parameterCount,
    license,
    localPath,
    manifestJson,
    validationStatus,
    validationNotes,
    inferenceStatus,
    inferenceNotes,
    capabilitiesJson,
    metadataVerified,
    sizeBytes,
    checksumSha256,
    createdAt,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is WorkspaceModelRow &&
          other.id == this.id &&
          other.workspaceId == this.workspaceId &&
          other.name == this.name &&
          other.modelIdentifier == this.modelIdentifier &&
          other.variant == this.variant &&
          other.category == this.category &&
          other.source == this.source &&
          other.format == this.format &&
          other.quantization == this.quantization &&
          other.providerConnectionId == this.providerConnectionId &&
          other.sourceRepo == this.sourceRepo &&
          other.revision == this.revision &&
          other.architecture == this.architecture &&
          other.parameterCount == this.parameterCount &&
          other.license == this.license &&
          other.localPath == this.localPath &&
          other.manifestJson == this.manifestJson &&
          other.validationStatus == this.validationStatus &&
          other.validationNotes == this.validationNotes &&
          other.inferenceStatus == this.inferenceStatus &&
          other.inferenceNotes == this.inferenceNotes &&
          other.capabilitiesJson == this.capabilitiesJson &&
          other.metadataVerified == this.metadataVerified &&
          other.sizeBytes == this.sizeBytes &&
          other.checksumSha256 == this.checksumSha256 &&
          other.createdAt == this.createdAt);
}

class WorkspaceModelsCompanion extends UpdateCompanion<WorkspaceModelRow> {
  final Value<String> id;
  final Value<String> workspaceId;
  final Value<String> name;
  final Value<String> modelIdentifier;
  final Value<String> variant;
  final Value<String> category;
  final Value<String> source;
  final Value<String> format;
  final Value<String> quantization;
  final Value<String?> providerConnectionId;
  final Value<String> sourceRepo;
  final Value<String> revision;
  final Value<String> architecture;
  final Value<String> parameterCount;
  final Value<String> license;
  final Value<String> localPath;
  final Value<String> manifestJson;
  final Value<String> validationStatus;
  final Value<String> validationNotes;
  final Value<String> inferenceStatus;
  final Value<String> inferenceNotes;
  final Value<String> capabilitiesJson;
  final Value<bool> metadataVerified;
  final Value<int?> sizeBytes;
  final Value<String> checksumSha256;
  final Value<int> createdAt;
  final Value<int> rowid;
  const WorkspaceModelsCompanion({
    this.id = const Value.absent(),
    this.workspaceId = const Value.absent(),
    this.name = const Value.absent(),
    this.modelIdentifier = const Value.absent(),
    this.variant = const Value.absent(),
    this.category = const Value.absent(),
    this.source = const Value.absent(),
    this.format = const Value.absent(),
    this.quantization = const Value.absent(),
    this.providerConnectionId = const Value.absent(),
    this.sourceRepo = const Value.absent(),
    this.revision = const Value.absent(),
    this.architecture = const Value.absent(),
    this.parameterCount = const Value.absent(),
    this.license = const Value.absent(),
    this.localPath = const Value.absent(),
    this.manifestJson = const Value.absent(),
    this.validationStatus = const Value.absent(),
    this.validationNotes = const Value.absent(),
    this.inferenceStatus = const Value.absent(),
    this.inferenceNotes = const Value.absent(),
    this.capabilitiesJson = const Value.absent(),
    this.metadataVerified = const Value.absent(),
    this.sizeBytes = const Value.absent(),
    this.checksumSha256 = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  WorkspaceModelsCompanion.insert({
    required String id,
    required String workspaceId,
    required String name,
    required String modelIdentifier,
    this.variant = const Value.absent(),
    required String category,
    required String source,
    required String format,
    this.quantization = const Value.absent(),
    this.providerConnectionId = const Value.absent(),
    this.sourceRepo = const Value.absent(),
    this.revision = const Value.absent(),
    this.architecture = const Value.absent(),
    this.parameterCount = const Value.absent(),
    this.license = const Value.absent(),
    this.localPath = const Value.absent(),
    this.manifestJson = const Value.absent(),
    this.validationStatus = const Value.absent(),
    this.validationNotes = const Value.absent(),
    this.inferenceStatus = const Value.absent(),
    this.inferenceNotes = const Value.absent(),
    this.capabilitiesJson = const Value.absent(),
    this.metadataVerified = const Value.absent(),
    this.sizeBytes = const Value.absent(),
    this.checksumSha256 = const Value.absent(),
    required int createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       workspaceId = Value(workspaceId),
       name = Value(name),
       modelIdentifier = Value(modelIdentifier),
       category = Value(category),
       source = Value(source),
       format = Value(format),
       createdAt = Value(createdAt);
  static Insertable<WorkspaceModelRow> custom({
    Expression<String>? id,
    Expression<String>? workspaceId,
    Expression<String>? name,
    Expression<String>? modelIdentifier,
    Expression<String>? variant,
    Expression<String>? category,
    Expression<String>? source,
    Expression<String>? format,
    Expression<String>? quantization,
    Expression<String>? providerConnectionId,
    Expression<String>? sourceRepo,
    Expression<String>? revision,
    Expression<String>? architecture,
    Expression<String>? parameterCount,
    Expression<String>? license,
    Expression<String>? localPath,
    Expression<String>? manifestJson,
    Expression<String>? validationStatus,
    Expression<String>? validationNotes,
    Expression<String>? inferenceStatus,
    Expression<String>? inferenceNotes,
    Expression<String>? capabilitiesJson,
    Expression<bool>? metadataVerified,
    Expression<int>? sizeBytes,
    Expression<String>? checksumSha256,
    Expression<int>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (workspaceId != null) 'workspace_id': workspaceId,
      if (name != null) 'name': name,
      if (modelIdentifier != null) 'model_identifier': modelIdentifier,
      if (variant != null) 'variant': variant,
      if (category != null) 'category': category,
      if (source != null) 'source': source,
      if (format != null) 'format': format,
      if (quantization != null) 'quantization': quantization,
      if (providerConnectionId != null)
        'provider_connection_id': providerConnectionId,
      if (sourceRepo != null) 'source_repo': sourceRepo,
      if (revision != null) 'revision': revision,
      if (architecture != null) 'architecture': architecture,
      if (parameterCount != null) 'parameter_count': parameterCount,
      if (license != null) 'license': license,
      if (localPath != null) 'local_path': localPath,
      if (manifestJson != null) 'manifest_json': manifestJson,
      if (validationStatus != null) 'validation_status': validationStatus,
      if (validationNotes != null) 'validation_notes': validationNotes,
      if (inferenceStatus != null) 'inference_status': inferenceStatus,
      if (inferenceNotes != null) 'inference_notes': inferenceNotes,
      if (capabilitiesJson != null) 'capabilities_json': capabilitiesJson,
      if (metadataVerified != null) 'metadata_verified': metadataVerified,
      if (sizeBytes != null) 'size_bytes': sizeBytes,
      if (checksumSha256 != null) 'checksum_sha256': checksumSha256,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  WorkspaceModelsCompanion copyWith({
    Value<String>? id,
    Value<String>? workspaceId,
    Value<String>? name,
    Value<String>? modelIdentifier,
    Value<String>? variant,
    Value<String>? category,
    Value<String>? source,
    Value<String>? format,
    Value<String>? quantization,
    Value<String?>? providerConnectionId,
    Value<String>? sourceRepo,
    Value<String>? revision,
    Value<String>? architecture,
    Value<String>? parameterCount,
    Value<String>? license,
    Value<String>? localPath,
    Value<String>? manifestJson,
    Value<String>? validationStatus,
    Value<String>? validationNotes,
    Value<String>? inferenceStatus,
    Value<String>? inferenceNotes,
    Value<String>? capabilitiesJson,
    Value<bool>? metadataVerified,
    Value<int?>? sizeBytes,
    Value<String>? checksumSha256,
    Value<int>? createdAt,
    Value<int>? rowid,
  }) {
    return WorkspaceModelsCompanion(
      id: id ?? this.id,
      workspaceId: workspaceId ?? this.workspaceId,
      name: name ?? this.name,
      modelIdentifier: modelIdentifier ?? this.modelIdentifier,
      variant: variant ?? this.variant,
      category: category ?? this.category,
      source: source ?? this.source,
      format: format ?? this.format,
      quantization: quantization ?? this.quantization,
      providerConnectionId: providerConnectionId ?? this.providerConnectionId,
      sourceRepo: sourceRepo ?? this.sourceRepo,
      revision: revision ?? this.revision,
      architecture: architecture ?? this.architecture,
      parameterCount: parameterCount ?? this.parameterCount,
      license: license ?? this.license,
      localPath: localPath ?? this.localPath,
      manifestJson: manifestJson ?? this.manifestJson,
      validationStatus: validationStatus ?? this.validationStatus,
      validationNotes: validationNotes ?? this.validationNotes,
      inferenceStatus: inferenceStatus ?? this.inferenceStatus,
      inferenceNotes: inferenceNotes ?? this.inferenceNotes,
      capabilitiesJson: capabilitiesJson ?? this.capabilitiesJson,
      metadataVerified: metadataVerified ?? this.metadataVerified,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      checksumSha256: checksumSha256 ?? this.checksumSha256,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (workspaceId.present) {
      map['workspace_id'] = Variable<String>(workspaceId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (modelIdentifier.present) {
      map['model_identifier'] = Variable<String>(modelIdentifier.value);
    }
    if (variant.present) {
      map['variant'] = Variable<String>(variant.value);
    }
    if (category.present) {
      map['category'] = Variable<String>(category.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (format.present) {
      map['format'] = Variable<String>(format.value);
    }
    if (quantization.present) {
      map['quantization'] = Variable<String>(quantization.value);
    }
    if (providerConnectionId.present) {
      map['provider_connection_id'] = Variable<String>(
        providerConnectionId.value,
      );
    }
    if (sourceRepo.present) {
      map['source_repo'] = Variable<String>(sourceRepo.value);
    }
    if (revision.present) {
      map['revision'] = Variable<String>(revision.value);
    }
    if (architecture.present) {
      map['architecture'] = Variable<String>(architecture.value);
    }
    if (parameterCount.present) {
      map['parameter_count'] = Variable<String>(parameterCount.value);
    }
    if (license.present) {
      map['license'] = Variable<String>(license.value);
    }
    if (localPath.present) {
      map['local_path'] = Variable<String>(localPath.value);
    }
    if (manifestJson.present) {
      map['manifest_json'] = Variable<String>(manifestJson.value);
    }
    if (validationStatus.present) {
      map['validation_status'] = Variable<String>(validationStatus.value);
    }
    if (validationNotes.present) {
      map['validation_notes'] = Variable<String>(validationNotes.value);
    }
    if (inferenceStatus.present) {
      map['inference_status'] = Variable<String>(inferenceStatus.value);
    }
    if (inferenceNotes.present) {
      map['inference_notes'] = Variable<String>(inferenceNotes.value);
    }
    if (capabilitiesJson.present) {
      map['capabilities_json'] = Variable<String>(capabilitiesJson.value);
    }
    if (metadataVerified.present) {
      map['metadata_verified'] = Variable<bool>(metadataVerified.value);
    }
    if (sizeBytes.present) {
      map['size_bytes'] = Variable<int>(sizeBytes.value);
    }
    if (checksumSha256.present) {
      map['checksum_sha256'] = Variable<String>(checksumSha256.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('WorkspaceModelsCompanion(')
          ..write('id: $id, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('name: $name, ')
          ..write('modelIdentifier: $modelIdentifier, ')
          ..write('variant: $variant, ')
          ..write('category: $category, ')
          ..write('source: $source, ')
          ..write('format: $format, ')
          ..write('quantization: $quantization, ')
          ..write('providerConnectionId: $providerConnectionId, ')
          ..write('sourceRepo: $sourceRepo, ')
          ..write('revision: $revision, ')
          ..write('architecture: $architecture, ')
          ..write('parameterCount: $parameterCount, ')
          ..write('license: $license, ')
          ..write('localPath: $localPath, ')
          ..write('manifestJson: $manifestJson, ')
          ..write('validationStatus: $validationStatus, ')
          ..write('validationNotes: $validationNotes, ')
          ..write('inferenceStatus: $inferenceStatus, ')
          ..write('inferenceNotes: $inferenceNotes, ')
          ..write('capabilitiesJson: $capabilitiesJson, ')
          ..write('metadataVerified: $metadataVerified, ')
          ..write('sizeBytes: $sizeBytes, ')
          ..write('checksumSha256: $checksumSha256, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ModelPlaygroundConversationsTable extends ModelPlaygroundConversations
    with TableInfo<$ModelPlaygroundConversationsTable, ModelPlaygroundConvRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ModelPlaygroundConversationsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _workspaceIdMeta = const VerificationMeta(
    'workspaceId',
  );
  @override
  late final GeneratedColumn<String> workspaceId = GeneratedColumn<String>(
    'workspace_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modelIdMeta = const VerificationMeta(
    'modelId',
  );
  @override
  late final GeneratedColumn<String> modelId = GeneratedColumn<String>(
    'model_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _systemPromptMeta = const VerificationMeta(
    'systemPrompt',
  );
  @override
  late final GeneratedColumn<String> systemPrompt = GeneratedColumn<String>(
    'system_prompt',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _temperatureMeta = const VerificationMeta(
    'temperature',
  );
  @override
  late final GeneratedColumn<double> temperature = GeneratedColumn<double>(
    'temperature',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.7),
  );
  static const VerificationMeta _topPMeta = const VerificationMeta('topP');
  @override
  late final GeneratedColumn<double> topP = GeneratedColumn<double>(
    'top_p',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.95),
  );
  static const VerificationMeta _maxTokensMeta = const VerificationMeta(
    'maxTokens',
  );
  @override
  late final GeneratedColumn<int> maxTokens = GeneratedColumn<int>(
    'max_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(2048),
  );
  static const VerificationMeta _reasoningEffortMeta = const VerificationMeta(
    'reasoningEffort',
  );
  @override
  late final GeneratedColumn<String> reasoningEffort = GeneratedColumn<String>(
    'reasoning_effort',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _modeMeta = const VerificationMeta('mode');
  @override
  late final GeneratedColumn<String> mode = GeneratedColumn<String>(
    'mode',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('raw_model'),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    workspaceId,
    modelId,
    title,
    systemPrompt,
    temperature,
    topP,
    maxTokens,
    reasoningEffort,
    mode,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'model_playground_conversations';
  @override
  VerificationContext validateIntegrity(
    Insertable<ModelPlaygroundConvRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('workspace_id')) {
      context.handle(
        _workspaceIdMeta,
        workspaceId.isAcceptableOrUnknown(
          data['workspace_id']!,
          _workspaceIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_workspaceIdMeta);
    }
    if (data.containsKey('model_id')) {
      context.handle(
        _modelIdMeta,
        modelId.isAcceptableOrUnknown(data['model_id']!, _modelIdMeta),
      );
    } else if (isInserting) {
      context.missing(_modelIdMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('system_prompt')) {
      context.handle(
        _systemPromptMeta,
        systemPrompt.isAcceptableOrUnknown(
          data['system_prompt']!,
          _systemPromptMeta,
        ),
      );
    }
    if (data.containsKey('temperature')) {
      context.handle(
        _temperatureMeta,
        temperature.isAcceptableOrUnknown(
          data['temperature']!,
          _temperatureMeta,
        ),
      );
    }
    if (data.containsKey('top_p')) {
      context.handle(
        _topPMeta,
        topP.isAcceptableOrUnknown(data['top_p']!, _topPMeta),
      );
    }
    if (data.containsKey('max_tokens')) {
      context.handle(
        _maxTokensMeta,
        maxTokens.isAcceptableOrUnknown(data['max_tokens']!, _maxTokensMeta),
      );
    }
    if (data.containsKey('reasoning_effort')) {
      context.handle(
        _reasoningEffortMeta,
        reasoningEffort.isAcceptableOrUnknown(
          data['reasoning_effort']!,
          _reasoningEffortMeta,
        ),
      );
    }
    if (data.containsKey('mode')) {
      context.handle(
        _modeMeta,
        mode.isAcceptableOrUnknown(data['mode']!, _modeMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ModelPlaygroundConvRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ModelPlaygroundConvRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      workspaceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}workspace_id'],
      )!,
      modelId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model_id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      systemPrompt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}system_prompt'],
      )!,
      temperature: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}temperature'],
      )!,
      topP: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}top_p'],
      )!,
      maxTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}max_tokens'],
      )!,
      reasoningEffort: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reasoning_effort'],
      )!,
      mode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mode'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $ModelPlaygroundConversationsTable createAlias(String alias) {
    return $ModelPlaygroundConversationsTable(attachedDatabase, alias);
  }
}

class ModelPlaygroundConvRow extends DataClass
    implements Insertable<ModelPlaygroundConvRow> {
  final String id;
  final String workspaceId;
  final String modelId;
  final String title;
  final String systemPrompt;
  final double temperature;
  final double topP;
  final int maxTokens;
  final String reasoningEffort;
  final String mode;
  final int updatedAt;
  const ModelPlaygroundConvRow({
    required this.id,
    required this.workspaceId,
    required this.modelId,
    required this.title,
    required this.systemPrompt,
    required this.temperature,
    required this.topP,
    required this.maxTokens,
    required this.reasoningEffort,
    required this.mode,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['workspace_id'] = Variable<String>(workspaceId);
    map['model_id'] = Variable<String>(modelId);
    map['title'] = Variable<String>(title);
    map['system_prompt'] = Variable<String>(systemPrompt);
    map['temperature'] = Variable<double>(temperature);
    map['top_p'] = Variable<double>(topP);
    map['max_tokens'] = Variable<int>(maxTokens);
    map['reasoning_effort'] = Variable<String>(reasoningEffort);
    map['mode'] = Variable<String>(mode);
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  ModelPlaygroundConversationsCompanion toCompanion(bool nullToAbsent) {
    return ModelPlaygroundConversationsCompanion(
      id: Value(id),
      workspaceId: Value(workspaceId),
      modelId: Value(modelId),
      title: Value(title),
      systemPrompt: Value(systemPrompt),
      temperature: Value(temperature),
      topP: Value(topP),
      maxTokens: Value(maxTokens),
      reasoningEffort: Value(reasoningEffort),
      mode: Value(mode),
      updatedAt: Value(updatedAt),
    );
  }

  factory ModelPlaygroundConvRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ModelPlaygroundConvRow(
      id: serializer.fromJson<String>(json['id']),
      workspaceId: serializer.fromJson<String>(json['workspaceId']),
      modelId: serializer.fromJson<String>(json['modelId']),
      title: serializer.fromJson<String>(json['title']),
      systemPrompt: serializer.fromJson<String>(json['systemPrompt']),
      temperature: serializer.fromJson<double>(json['temperature']),
      topP: serializer.fromJson<double>(json['topP']),
      maxTokens: serializer.fromJson<int>(json['maxTokens']),
      reasoningEffort: serializer.fromJson<String>(json['reasoningEffort']),
      mode: serializer.fromJson<String>(json['mode']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'workspaceId': serializer.toJson<String>(workspaceId),
      'modelId': serializer.toJson<String>(modelId),
      'title': serializer.toJson<String>(title),
      'systemPrompt': serializer.toJson<String>(systemPrompt),
      'temperature': serializer.toJson<double>(temperature),
      'topP': serializer.toJson<double>(topP),
      'maxTokens': serializer.toJson<int>(maxTokens),
      'reasoningEffort': serializer.toJson<String>(reasoningEffort),
      'mode': serializer.toJson<String>(mode),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  ModelPlaygroundConvRow copyWith({
    String? id,
    String? workspaceId,
    String? modelId,
    String? title,
    String? systemPrompt,
    double? temperature,
    double? topP,
    int? maxTokens,
    String? reasoningEffort,
    String? mode,
    int? updatedAt,
  }) => ModelPlaygroundConvRow(
    id: id ?? this.id,
    workspaceId: workspaceId ?? this.workspaceId,
    modelId: modelId ?? this.modelId,
    title: title ?? this.title,
    systemPrompt: systemPrompt ?? this.systemPrompt,
    temperature: temperature ?? this.temperature,
    topP: topP ?? this.topP,
    maxTokens: maxTokens ?? this.maxTokens,
    reasoningEffort: reasoningEffort ?? this.reasoningEffort,
    mode: mode ?? this.mode,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  ModelPlaygroundConvRow copyWithCompanion(
    ModelPlaygroundConversationsCompanion data,
  ) {
    return ModelPlaygroundConvRow(
      id: data.id.present ? data.id.value : this.id,
      workspaceId: data.workspaceId.present
          ? data.workspaceId.value
          : this.workspaceId,
      modelId: data.modelId.present ? data.modelId.value : this.modelId,
      title: data.title.present ? data.title.value : this.title,
      systemPrompt: data.systemPrompt.present
          ? data.systemPrompt.value
          : this.systemPrompt,
      temperature: data.temperature.present
          ? data.temperature.value
          : this.temperature,
      topP: data.topP.present ? data.topP.value : this.topP,
      maxTokens: data.maxTokens.present ? data.maxTokens.value : this.maxTokens,
      reasoningEffort: data.reasoningEffort.present
          ? data.reasoningEffort.value
          : this.reasoningEffort,
      mode: data.mode.present ? data.mode.value : this.mode,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ModelPlaygroundConvRow(')
          ..write('id: $id, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('modelId: $modelId, ')
          ..write('title: $title, ')
          ..write('systemPrompt: $systemPrompt, ')
          ..write('temperature: $temperature, ')
          ..write('topP: $topP, ')
          ..write('maxTokens: $maxTokens, ')
          ..write('reasoningEffort: $reasoningEffort, ')
          ..write('mode: $mode, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    workspaceId,
    modelId,
    title,
    systemPrompt,
    temperature,
    topP,
    maxTokens,
    reasoningEffort,
    mode,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ModelPlaygroundConvRow &&
          other.id == this.id &&
          other.workspaceId == this.workspaceId &&
          other.modelId == this.modelId &&
          other.title == this.title &&
          other.systemPrompt == this.systemPrompt &&
          other.temperature == this.temperature &&
          other.topP == this.topP &&
          other.maxTokens == this.maxTokens &&
          other.reasoningEffort == this.reasoningEffort &&
          other.mode == this.mode &&
          other.updatedAt == this.updatedAt);
}

class ModelPlaygroundConversationsCompanion
    extends UpdateCompanion<ModelPlaygroundConvRow> {
  final Value<String> id;
  final Value<String> workspaceId;
  final Value<String> modelId;
  final Value<String> title;
  final Value<String> systemPrompt;
  final Value<double> temperature;
  final Value<double> topP;
  final Value<int> maxTokens;
  final Value<String> reasoningEffort;
  final Value<String> mode;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const ModelPlaygroundConversationsCompanion({
    this.id = const Value.absent(),
    this.workspaceId = const Value.absent(),
    this.modelId = const Value.absent(),
    this.title = const Value.absent(),
    this.systemPrompt = const Value.absent(),
    this.temperature = const Value.absent(),
    this.topP = const Value.absent(),
    this.maxTokens = const Value.absent(),
    this.reasoningEffort = const Value.absent(),
    this.mode = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ModelPlaygroundConversationsCompanion.insert({
    required String id,
    required String workspaceId,
    required String modelId,
    required String title,
    this.systemPrompt = const Value.absent(),
    this.temperature = const Value.absent(),
    this.topP = const Value.absent(),
    this.maxTokens = const Value.absent(),
    this.reasoningEffort = const Value.absent(),
    this.mode = const Value.absent(),
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       workspaceId = Value(workspaceId),
       modelId = Value(modelId),
       title = Value(title),
       updatedAt = Value(updatedAt);
  static Insertable<ModelPlaygroundConvRow> custom({
    Expression<String>? id,
    Expression<String>? workspaceId,
    Expression<String>? modelId,
    Expression<String>? title,
    Expression<String>? systemPrompt,
    Expression<double>? temperature,
    Expression<double>? topP,
    Expression<int>? maxTokens,
    Expression<String>? reasoningEffort,
    Expression<String>? mode,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (workspaceId != null) 'workspace_id': workspaceId,
      if (modelId != null) 'model_id': modelId,
      if (title != null) 'title': title,
      if (systemPrompt != null) 'system_prompt': systemPrompt,
      if (temperature != null) 'temperature': temperature,
      if (topP != null) 'top_p': topP,
      if (maxTokens != null) 'max_tokens': maxTokens,
      if (reasoningEffort != null) 'reasoning_effort': reasoningEffort,
      if (mode != null) 'mode': mode,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ModelPlaygroundConversationsCompanion copyWith({
    Value<String>? id,
    Value<String>? workspaceId,
    Value<String>? modelId,
    Value<String>? title,
    Value<String>? systemPrompt,
    Value<double>? temperature,
    Value<double>? topP,
    Value<int>? maxTokens,
    Value<String>? reasoningEffort,
    Value<String>? mode,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return ModelPlaygroundConversationsCompanion(
      id: id ?? this.id,
      workspaceId: workspaceId ?? this.workspaceId,
      modelId: modelId ?? this.modelId,
      title: title ?? this.title,
      systemPrompt: systemPrompt ?? this.systemPrompt,
      temperature: temperature ?? this.temperature,
      topP: topP ?? this.topP,
      maxTokens: maxTokens ?? this.maxTokens,
      reasoningEffort: reasoningEffort ?? this.reasoningEffort,
      mode: mode ?? this.mode,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (workspaceId.present) {
      map['workspace_id'] = Variable<String>(workspaceId.value);
    }
    if (modelId.present) {
      map['model_id'] = Variable<String>(modelId.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (systemPrompt.present) {
      map['system_prompt'] = Variable<String>(systemPrompt.value);
    }
    if (temperature.present) {
      map['temperature'] = Variable<double>(temperature.value);
    }
    if (topP.present) {
      map['top_p'] = Variable<double>(topP.value);
    }
    if (maxTokens.present) {
      map['max_tokens'] = Variable<int>(maxTokens.value);
    }
    if (reasoningEffort.present) {
      map['reasoning_effort'] = Variable<String>(reasoningEffort.value);
    }
    if (mode.present) {
      map['mode'] = Variable<String>(mode.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ModelPlaygroundConversationsCompanion(')
          ..write('id: $id, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('modelId: $modelId, ')
          ..write('title: $title, ')
          ..write('systemPrompt: $systemPrompt, ')
          ..write('temperature: $temperature, ')
          ..write('topP: $topP, ')
          ..write('maxTokens: $maxTokens, ')
          ..write('reasoningEffort: $reasoningEffort, ')
          ..write('mode: $mode, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ModelPlaygroundMessagesTable extends ModelPlaygroundMessages
    with TableInfo<$ModelPlaygroundMessagesTable, ModelPlaygroundMsgRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ModelPlaygroundMessagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _conversationIdMeta = const VerificationMeta(
    'conversationId',
  );
  @override
  late final GeneratedColumn<String> conversationId = GeneratedColumn<String>(
    'conversation_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _roleMeta = const VerificationMeta('role');
  @override
  late final GeneratedColumn<String> role = GeneratedColumn<String>(
    'role',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentMeta = const VerificationMeta(
    'content',
  );
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
    'content',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modelRefMeta = const VerificationMeta(
    'modelRef',
  );
  @override
  late final GeneratedColumn<String> modelRef = GeneratedColumn<String>(
    'model_ref',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _attachmentsJsonMeta = const VerificationMeta(
    'attachmentsJson',
  );
  @override
  late final GeneratedColumn<String> attachmentsJson = GeneratedColumn<String>(
    'attachments_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _reasoningTextMeta = const VerificationMeta(
    'reasoningText',
  );
  @override
  late final GeneratedColumn<String> reasoningText = GeneratedColumn<String>(
    'reasoning_text',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _toolEventsJsonMeta = const VerificationMeta(
    'toolEventsJson',
  );
  @override
  late final GeneratedColumn<String> toolEventsJson = GeneratedColumn<String>(
    'tool_events_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    conversationId,
    role,
    content,
    modelRef,
    attachmentsJson,
    reasoningText,
    toolEventsJson,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'model_playground_messages';
  @override
  VerificationContext validateIntegrity(
    Insertable<ModelPlaygroundMsgRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('conversation_id')) {
      context.handle(
        _conversationIdMeta,
        conversationId.isAcceptableOrUnknown(
          data['conversation_id']!,
          _conversationIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_conversationIdMeta);
    }
    if (data.containsKey('role')) {
      context.handle(
        _roleMeta,
        role.isAcceptableOrUnknown(data['role']!, _roleMeta),
      );
    } else if (isInserting) {
      context.missing(_roleMeta);
    }
    if (data.containsKey('content')) {
      context.handle(
        _contentMeta,
        content.isAcceptableOrUnknown(data['content']!, _contentMeta),
      );
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    if (data.containsKey('model_ref')) {
      context.handle(
        _modelRefMeta,
        modelRef.isAcceptableOrUnknown(data['model_ref']!, _modelRefMeta),
      );
    }
    if (data.containsKey('attachments_json')) {
      context.handle(
        _attachmentsJsonMeta,
        attachmentsJson.isAcceptableOrUnknown(
          data['attachments_json']!,
          _attachmentsJsonMeta,
        ),
      );
    }
    if (data.containsKey('reasoning_text')) {
      context.handle(
        _reasoningTextMeta,
        reasoningText.isAcceptableOrUnknown(
          data['reasoning_text']!,
          _reasoningTextMeta,
        ),
      );
    }
    if (data.containsKey('tool_events_json')) {
      context.handle(
        _toolEventsJsonMeta,
        toolEventsJson.isAcceptableOrUnknown(
          data['tool_events_json']!,
          _toolEventsJsonMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ModelPlaygroundMsgRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ModelPlaygroundMsgRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      conversationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}conversation_id'],
      )!,
      role: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}role'],
      )!,
      content: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content'],
      )!,
      modelRef: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model_ref'],
      )!,
      attachmentsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}attachments_json'],
      )!,
      reasoningText: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reasoning_text'],
      )!,
      toolEventsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tool_events_json'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $ModelPlaygroundMessagesTable createAlias(String alias) {
    return $ModelPlaygroundMessagesTable(attachedDatabase, alias);
  }
}

class ModelPlaygroundMsgRow extends DataClass
    implements Insertable<ModelPlaygroundMsgRow> {
  final String id;
  final String conversationId;
  final String role;
  final String content;
  final String modelRef;
  final String attachmentsJson;
  final String reasoningText;
  final String toolEventsJson;
  final int createdAt;
  const ModelPlaygroundMsgRow({
    required this.id,
    required this.conversationId,
    required this.role,
    required this.content,
    required this.modelRef,
    required this.attachmentsJson,
    required this.reasoningText,
    required this.toolEventsJson,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['conversation_id'] = Variable<String>(conversationId);
    map['role'] = Variable<String>(role);
    map['content'] = Variable<String>(content);
    map['model_ref'] = Variable<String>(modelRef);
    map['attachments_json'] = Variable<String>(attachmentsJson);
    map['reasoning_text'] = Variable<String>(reasoningText);
    map['tool_events_json'] = Variable<String>(toolEventsJson);
    map['created_at'] = Variable<int>(createdAt);
    return map;
  }

  ModelPlaygroundMessagesCompanion toCompanion(bool nullToAbsent) {
    return ModelPlaygroundMessagesCompanion(
      id: Value(id),
      conversationId: Value(conversationId),
      role: Value(role),
      content: Value(content),
      modelRef: Value(modelRef),
      attachmentsJson: Value(attachmentsJson),
      reasoningText: Value(reasoningText),
      toolEventsJson: Value(toolEventsJson),
      createdAt: Value(createdAt),
    );
  }

  factory ModelPlaygroundMsgRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ModelPlaygroundMsgRow(
      id: serializer.fromJson<String>(json['id']),
      conversationId: serializer.fromJson<String>(json['conversationId']),
      role: serializer.fromJson<String>(json['role']),
      content: serializer.fromJson<String>(json['content']),
      modelRef: serializer.fromJson<String>(json['modelRef']),
      attachmentsJson: serializer.fromJson<String>(json['attachmentsJson']),
      reasoningText: serializer.fromJson<String>(json['reasoningText']),
      toolEventsJson: serializer.fromJson<String>(json['toolEventsJson']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'conversationId': serializer.toJson<String>(conversationId),
      'role': serializer.toJson<String>(role),
      'content': serializer.toJson<String>(content),
      'modelRef': serializer.toJson<String>(modelRef),
      'attachmentsJson': serializer.toJson<String>(attachmentsJson),
      'reasoningText': serializer.toJson<String>(reasoningText),
      'toolEventsJson': serializer.toJson<String>(toolEventsJson),
      'createdAt': serializer.toJson<int>(createdAt),
    };
  }

  ModelPlaygroundMsgRow copyWith({
    String? id,
    String? conversationId,
    String? role,
    String? content,
    String? modelRef,
    String? attachmentsJson,
    String? reasoningText,
    String? toolEventsJson,
    int? createdAt,
  }) => ModelPlaygroundMsgRow(
    id: id ?? this.id,
    conversationId: conversationId ?? this.conversationId,
    role: role ?? this.role,
    content: content ?? this.content,
    modelRef: modelRef ?? this.modelRef,
    attachmentsJson: attachmentsJson ?? this.attachmentsJson,
    reasoningText: reasoningText ?? this.reasoningText,
    toolEventsJson: toolEventsJson ?? this.toolEventsJson,
    createdAt: createdAt ?? this.createdAt,
  );
  ModelPlaygroundMsgRow copyWithCompanion(
    ModelPlaygroundMessagesCompanion data,
  ) {
    return ModelPlaygroundMsgRow(
      id: data.id.present ? data.id.value : this.id,
      conversationId: data.conversationId.present
          ? data.conversationId.value
          : this.conversationId,
      role: data.role.present ? data.role.value : this.role,
      content: data.content.present ? data.content.value : this.content,
      modelRef: data.modelRef.present ? data.modelRef.value : this.modelRef,
      attachmentsJson: data.attachmentsJson.present
          ? data.attachmentsJson.value
          : this.attachmentsJson,
      reasoningText: data.reasoningText.present
          ? data.reasoningText.value
          : this.reasoningText,
      toolEventsJson: data.toolEventsJson.present
          ? data.toolEventsJson.value
          : this.toolEventsJson,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ModelPlaygroundMsgRow(')
          ..write('id: $id, ')
          ..write('conversationId: $conversationId, ')
          ..write('role: $role, ')
          ..write('content: $content, ')
          ..write('modelRef: $modelRef, ')
          ..write('attachmentsJson: $attachmentsJson, ')
          ..write('reasoningText: $reasoningText, ')
          ..write('toolEventsJson: $toolEventsJson, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    conversationId,
    role,
    content,
    modelRef,
    attachmentsJson,
    reasoningText,
    toolEventsJson,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ModelPlaygroundMsgRow &&
          other.id == this.id &&
          other.conversationId == this.conversationId &&
          other.role == this.role &&
          other.content == this.content &&
          other.modelRef == this.modelRef &&
          other.attachmentsJson == this.attachmentsJson &&
          other.reasoningText == this.reasoningText &&
          other.toolEventsJson == this.toolEventsJson &&
          other.createdAt == this.createdAt);
}

class ModelPlaygroundMessagesCompanion
    extends UpdateCompanion<ModelPlaygroundMsgRow> {
  final Value<String> id;
  final Value<String> conversationId;
  final Value<String> role;
  final Value<String> content;
  final Value<String> modelRef;
  final Value<String> attachmentsJson;
  final Value<String> reasoningText;
  final Value<String> toolEventsJson;
  final Value<int> createdAt;
  final Value<int> rowid;
  const ModelPlaygroundMessagesCompanion({
    this.id = const Value.absent(),
    this.conversationId = const Value.absent(),
    this.role = const Value.absent(),
    this.content = const Value.absent(),
    this.modelRef = const Value.absent(),
    this.attachmentsJson = const Value.absent(),
    this.reasoningText = const Value.absent(),
    this.toolEventsJson = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ModelPlaygroundMessagesCompanion.insert({
    required String id,
    required String conversationId,
    required String role,
    required String content,
    this.modelRef = const Value.absent(),
    this.attachmentsJson = const Value.absent(),
    this.reasoningText = const Value.absent(),
    this.toolEventsJson = const Value.absent(),
    required int createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       conversationId = Value(conversationId),
       role = Value(role),
       content = Value(content),
       createdAt = Value(createdAt);
  static Insertable<ModelPlaygroundMsgRow> custom({
    Expression<String>? id,
    Expression<String>? conversationId,
    Expression<String>? role,
    Expression<String>? content,
    Expression<String>? modelRef,
    Expression<String>? attachmentsJson,
    Expression<String>? reasoningText,
    Expression<String>? toolEventsJson,
    Expression<int>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (conversationId != null) 'conversation_id': conversationId,
      if (role != null) 'role': role,
      if (content != null) 'content': content,
      if (modelRef != null) 'model_ref': modelRef,
      if (attachmentsJson != null) 'attachments_json': attachmentsJson,
      if (reasoningText != null) 'reasoning_text': reasoningText,
      if (toolEventsJson != null) 'tool_events_json': toolEventsJson,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ModelPlaygroundMessagesCompanion copyWith({
    Value<String>? id,
    Value<String>? conversationId,
    Value<String>? role,
    Value<String>? content,
    Value<String>? modelRef,
    Value<String>? attachmentsJson,
    Value<String>? reasoningText,
    Value<String>? toolEventsJson,
    Value<int>? createdAt,
    Value<int>? rowid,
  }) {
    return ModelPlaygroundMessagesCompanion(
      id: id ?? this.id,
      conversationId: conversationId ?? this.conversationId,
      role: role ?? this.role,
      content: content ?? this.content,
      modelRef: modelRef ?? this.modelRef,
      attachmentsJson: attachmentsJson ?? this.attachmentsJson,
      reasoningText: reasoningText ?? this.reasoningText,
      toolEventsJson: toolEventsJson ?? this.toolEventsJson,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (conversationId.present) {
      map['conversation_id'] = Variable<String>(conversationId.value);
    }
    if (role.present) {
      map['role'] = Variable<String>(role.value);
    }
    if (content.present) {
      map['content'] = Variable<String>(content.value);
    }
    if (modelRef.present) {
      map['model_ref'] = Variable<String>(modelRef.value);
    }
    if (attachmentsJson.present) {
      map['attachments_json'] = Variable<String>(attachmentsJson.value);
    }
    if (reasoningText.present) {
      map['reasoning_text'] = Variable<String>(reasoningText.value);
    }
    if (toolEventsJson.present) {
      map['tool_events_json'] = Variable<String>(toolEventsJson.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ModelPlaygroundMessagesCompanion(')
          ..write('id: $id, ')
          ..write('conversationId: $conversationId, ')
          ..write('role: $role, ')
          ..write('content: $content, ')
          ..write('modelRef: $modelRef, ')
          ..write('attachmentsJson: $attachmentsJson, ')
          ..write('reasoningText: $reasoningText, ')
          ..write('toolEventsJson: $toolEventsJson, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SpeechProviderConnectionsTable extends SpeechProviderConnections
    with TableInfo<$SpeechProviderConnectionsTable, SpeechProviderConnRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SpeechProviderConnectionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _workspaceIdMeta = const VerificationMeta(
    'workspaceId',
  );
  @override
  late final GeneratedColumn<String> workspaceId = GeneratedColumn<String>(
    'workspace_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endpointUrlMeta = const VerificationMeta(
    'endpointUrl',
  );
  @override
  late final GeneratedColumn<String> endpointUrl = GeneratedColumn<String>(
    'endpoint_url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _apiKeyMeta = const VerificationMeta('apiKey');
  @override
  late final GeneratedColumn<String> apiKey = GeneratedColumn<String>(
    'api_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _extraConfigJsonMeta = const VerificationMeta(
    'extraConfigJson',
  );
  @override
  late final GeneratedColumn<String> extraConfigJson = GeneratedColumn<String>(
    'extra_config_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _enabledMeta = const VerificationMeta(
    'enabled',
  );
  @override
  late final GeneratedColumn<bool> enabled = GeneratedColumn<bool>(
    'enabled',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("enabled" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _isConnectedMeta = const VerificationMeta(
    'isConnected',
  );
  @override
  late final GeneratedColumn<bool> isConnected = GeneratedColumn<bool>(
    'is_connected',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_connected" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _lastVerifiedAtMeta = const VerificationMeta(
    'lastVerifiedAt',
  );
  @override
  late final GeneratedColumn<int> lastVerifiedAt = GeneratedColumn<int>(
    'last_verified_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastErrorMeta = const VerificationMeta(
    'lastError',
  );
  @override
  late final GeneratedColumn<String> lastError = GeneratedColumn<String>(
    'last_error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    workspaceId,
    kind,
    name,
    endpointUrl,
    apiKey,
    extraConfigJson,
    enabled,
    isConnected,
    lastVerifiedAt,
    lastError,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'speech_provider_connections';
  @override
  VerificationContext validateIntegrity(
    Insertable<SpeechProviderConnRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('workspace_id')) {
      context.handle(
        _workspaceIdMeta,
        workspaceId.isAcceptableOrUnknown(
          data['workspace_id']!,
          _workspaceIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_workspaceIdMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('endpoint_url')) {
      context.handle(
        _endpointUrlMeta,
        endpointUrl.isAcceptableOrUnknown(
          data['endpoint_url']!,
          _endpointUrlMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_endpointUrlMeta);
    }
    if (data.containsKey('api_key')) {
      context.handle(
        _apiKeyMeta,
        apiKey.isAcceptableOrUnknown(data['api_key']!, _apiKeyMeta),
      );
    }
    if (data.containsKey('extra_config_json')) {
      context.handle(
        _extraConfigJsonMeta,
        extraConfigJson.isAcceptableOrUnknown(
          data['extra_config_json']!,
          _extraConfigJsonMeta,
        ),
      );
    }
    if (data.containsKey('enabled')) {
      context.handle(
        _enabledMeta,
        enabled.isAcceptableOrUnknown(data['enabled']!, _enabledMeta),
      );
    }
    if (data.containsKey('is_connected')) {
      context.handle(
        _isConnectedMeta,
        isConnected.isAcceptableOrUnknown(
          data['is_connected']!,
          _isConnectedMeta,
        ),
      );
    }
    if (data.containsKey('last_verified_at')) {
      context.handle(
        _lastVerifiedAtMeta,
        lastVerifiedAt.isAcceptableOrUnknown(
          data['last_verified_at']!,
          _lastVerifiedAtMeta,
        ),
      );
    }
    if (data.containsKey('last_error')) {
      context.handle(
        _lastErrorMeta,
        lastError.isAcceptableOrUnknown(data['last_error']!, _lastErrorMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SpeechProviderConnRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SpeechProviderConnRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      workspaceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}workspace_id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      endpointUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}endpoint_url'],
      )!,
      apiKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}api_key'],
      )!,
      extraConfigJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}extra_config_json'],
      )!,
      enabled: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}enabled'],
      )!,
      isConnected: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_connected'],
      )!,
      lastVerifiedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_verified_at'],
      ),
      lastError: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_error'],
      ),
    );
  }

  @override
  $SpeechProviderConnectionsTable createAlias(String alias) {
    return $SpeechProviderConnectionsTable(attachedDatabase, alias);
  }
}

class SpeechProviderConnRow extends DataClass
    implements Insertable<SpeechProviderConnRow> {
  final String id;
  final String workspaceId;
  final String kind;
  final String name;
  final String endpointUrl;
  final String apiKey;
  final String extraConfigJson;
  final bool enabled;
  final bool isConnected;
  final int? lastVerifiedAt;
  final String? lastError;
  const SpeechProviderConnRow({
    required this.id,
    required this.workspaceId,
    required this.kind,
    required this.name,
    required this.endpointUrl,
    required this.apiKey,
    required this.extraConfigJson,
    required this.enabled,
    required this.isConnected,
    this.lastVerifiedAt,
    this.lastError,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['workspace_id'] = Variable<String>(workspaceId);
    map['kind'] = Variable<String>(kind);
    map['name'] = Variable<String>(name);
    map['endpoint_url'] = Variable<String>(endpointUrl);
    map['api_key'] = Variable<String>(apiKey);
    map['extra_config_json'] = Variable<String>(extraConfigJson);
    map['enabled'] = Variable<bool>(enabled);
    map['is_connected'] = Variable<bool>(isConnected);
    if (!nullToAbsent || lastVerifiedAt != null) {
      map['last_verified_at'] = Variable<int>(lastVerifiedAt);
    }
    if (!nullToAbsent || lastError != null) {
      map['last_error'] = Variable<String>(lastError);
    }
    return map;
  }

  SpeechProviderConnectionsCompanion toCompanion(bool nullToAbsent) {
    return SpeechProviderConnectionsCompanion(
      id: Value(id),
      workspaceId: Value(workspaceId),
      kind: Value(kind),
      name: Value(name),
      endpointUrl: Value(endpointUrl),
      apiKey: Value(apiKey),
      extraConfigJson: Value(extraConfigJson),
      enabled: Value(enabled),
      isConnected: Value(isConnected),
      lastVerifiedAt: lastVerifiedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastVerifiedAt),
      lastError: lastError == null && nullToAbsent
          ? const Value.absent()
          : Value(lastError),
    );
  }

  factory SpeechProviderConnRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SpeechProviderConnRow(
      id: serializer.fromJson<String>(json['id']),
      workspaceId: serializer.fromJson<String>(json['workspaceId']),
      kind: serializer.fromJson<String>(json['kind']),
      name: serializer.fromJson<String>(json['name']),
      endpointUrl: serializer.fromJson<String>(json['endpointUrl']),
      apiKey: serializer.fromJson<String>(json['apiKey']),
      extraConfigJson: serializer.fromJson<String>(json['extraConfigJson']),
      enabled: serializer.fromJson<bool>(json['enabled']),
      isConnected: serializer.fromJson<bool>(json['isConnected']),
      lastVerifiedAt: serializer.fromJson<int?>(json['lastVerifiedAt']),
      lastError: serializer.fromJson<String?>(json['lastError']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'workspaceId': serializer.toJson<String>(workspaceId),
      'kind': serializer.toJson<String>(kind),
      'name': serializer.toJson<String>(name),
      'endpointUrl': serializer.toJson<String>(endpointUrl),
      'apiKey': serializer.toJson<String>(apiKey),
      'extraConfigJson': serializer.toJson<String>(extraConfigJson),
      'enabled': serializer.toJson<bool>(enabled),
      'isConnected': serializer.toJson<bool>(isConnected),
      'lastVerifiedAt': serializer.toJson<int?>(lastVerifiedAt),
      'lastError': serializer.toJson<String?>(lastError),
    };
  }

  SpeechProviderConnRow copyWith({
    String? id,
    String? workspaceId,
    String? kind,
    String? name,
    String? endpointUrl,
    String? apiKey,
    String? extraConfigJson,
    bool? enabled,
    bool? isConnected,
    Value<int?> lastVerifiedAt = const Value.absent(),
    Value<String?> lastError = const Value.absent(),
  }) => SpeechProviderConnRow(
    id: id ?? this.id,
    workspaceId: workspaceId ?? this.workspaceId,
    kind: kind ?? this.kind,
    name: name ?? this.name,
    endpointUrl: endpointUrl ?? this.endpointUrl,
    apiKey: apiKey ?? this.apiKey,
    extraConfigJson: extraConfigJson ?? this.extraConfigJson,
    enabled: enabled ?? this.enabled,
    isConnected: isConnected ?? this.isConnected,
    lastVerifiedAt: lastVerifiedAt.present
        ? lastVerifiedAt.value
        : this.lastVerifiedAt,
    lastError: lastError.present ? lastError.value : this.lastError,
  );
  SpeechProviderConnRow copyWithCompanion(
    SpeechProviderConnectionsCompanion data,
  ) {
    return SpeechProviderConnRow(
      id: data.id.present ? data.id.value : this.id,
      workspaceId: data.workspaceId.present
          ? data.workspaceId.value
          : this.workspaceId,
      kind: data.kind.present ? data.kind.value : this.kind,
      name: data.name.present ? data.name.value : this.name,
      endpointUrl: data.endpointUrl.present
          ? data.endpointUrl.value
          : this.endpointUrl,
      apiKey: data.apiKey.present ? data.apiKey.value : this.apiKey,
      extraConfigJson: data.extraConfigJson.present
          ? data.extraConfigJson.value
          : this.extraConfigJson,
      enabled: data.enabled.present ? data.enabled.value : this.enabled,
      isConnected: data.isConnected.present
          ? data.isConnected.value
          : this.isConnected,
      lastVerifiedAt: data.lastVerifiedAt.present
          ? data.lastVerifiedAt.value
          : this.lastVerifiedAt,
      lastError: data.lastError.present ? data.lastError.value : this.lastError,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SpeechProviderConnRow(')
          ..write('id: $id, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('kind: $kind, ')
          ..write('name: $name, ')
          ..write('endpointUrl: $endpointUrl, ')
          ..write('apiKey: $apiKey, ')
          ..write('extraConfigJson: $extraConfigJson, ')
          ..write('enabled: $enabled, ')
          ..write('isConnected: $isConnected, ')
          ..write('lastVerifiedAt: $lastVerifiedAt, ')
          ..write('lastError: $lastError')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    workspaceId,
    kind,
    name,
    endpointUrl,
    apiKey,
    extraConfigJson,
    enabled,
    isConnected,
    lastVerifiedAt,
    lastError,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SpeechProviderConnRow &&
          other.id == this.id &&
          other.workspaceId == this.workspaceId &&
          other.kind == this.kind &&
          other.name == this.name &&
          other.endpointUrl == this.endpointUrl &&
          other.apiKey == this.apiKey &&
          other.extraConfigJson == this.extraConfigJson &&
          other.enabled == this.enabled &&
          other.isConnected == this.isConnected &&
          other.lastVerifiedAt == this.lastVerifiedAt &&
          other.lastError == this.lastError);
}

class SpeechProviderConnectionsCompanion
    extends UpdateCompanion<SpeechProviderConnRow> {
  final Value<String> id;
  final Value<String> workspaceId;
  final Value<String> kind;
  final Value<String> name;
  final Value<String> endpointUrl;
  final Value<String> apiKey;
  final Value<String> extraConfigJson;
  final Value<bool> enabled;
  final Value<bool> isConnected;
  final Value<int?> lastVerifiedAt;
  final Value<String?> lastError;
  final Value<int> rowid;
  const SpeechProviderConnectionsCompanion({
    this.id = const Value.absent(),
    this.workspaceId = const Value.absent(),
    this.kind = const Value.absent(),
    this.name = const Value.absent(),
    this.endpointUrl = const Value.absent(),
    this.apiKey = const Value.absent(),
    this.extraConfigJson = const Value.absent(),
    this.enabled = const Value.absent(),
    this.isConnected = const Value.absent(),
    this.lastVerifiedAt = const Value.absent(),
    this.lastError = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SpeechProviderConnectionsCompanion.insert({
    required String id,
    required String workspaceId,
    required String kind,
    required String name,
    required String endpointUrl,
    this.apiKey = const Value.absent(),
    this.extraConfigJson = const Value.absent(),
    this.enabled = const Value.absent(),
    this.isConnected = const Value.absent(),
    this.lastVerifiedAt = const Value.absent(),
    this.lastError = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       workspaceId = Value(workspaceId),
       kind = Value(kind),
       name = Value(name),
       endpointUrl = Value(endpointUrl);
  static Insertable<SpeechProviderConnRow> custom({
    Expression<String>? id,
    Expression<String>? workspaceId,
    Expression<String>? kind,
    Expression<String>? name,
    Expression<String>? endpointUrl,
    Expression<String>? apiKey,
    Expression<String>? extraConfigJson,
    Expression<bool>? enabled,
    Expression<bool>? isConnected,
    Expression<int>? lastVerifiedAt,
    Expression<String>? lastError,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (workspaceId != null) 'workspace_id': workspaceId,
      if (kind != null) 'kind': kind,
      if (name != null) 'name': name,
      if (endpointUrl != null) 'endpoint_url': endpointUrl,
      if (apiKey != null) 'api_key': apiKey,
      if (extraConfigJson != null) 'extra_config_json': extraConfigJson,
      if (enabled != null) 'enabled': enabled,
      if (isConnected != null) 'is_connected': isConnected,
      if (lastVerifiedAt != null) 'last_verified_at': lastVerifiedAt,
      if (lastError != null) 'last_error': lastError,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SpeechProviderConnectionsCompanion copyWith({
    Value<String>? id,
    Value<String>? workspaceId,
    Value<String>? kind,
    Value<String>? name,
    Value<String>? endpointUrl,
    Value<String>? apiKey,
    Value<String>? extraConfigJson,
    Value<bool>? enabled,
    Value<bool>? isConnected,
    Value<int?>? lastVerifiedAt,
    Value<String?>? lastError,
    Value<int>? rowid,
  }) {
    return SpeechProviderConnectionsCompanion(
      id: id ?? this.id,
      workspaceId: workspaceId ?? this.workspaceId,
      kind: kind ?? this.kind,
      name: name ?? this.name,
      endpointUrl: endpointUrl ?? this.endpointUrl,
      apiKey: apiKey ?? this.apiKey,
      extraConfigJson: extraConfigJson ?? this.extraConfigJson,
      enabled: enabled ?? this.enabled,
      isConnected: isConnected ?? this.isConnected,
      lastVerifiedAt: lastVerifiedAt ?? this.lastVerifiedAt,
      lastError: lastError ?? this.lastError,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (workspaceId.present) {
      map['workspace_id'] = Variable<String>(workspaceId.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (endpointUrl.present) {
      map['endpoint_url'] = Variable<String>(endpointUrl.value);
    }
    if (apiKey.present) {
      map['api_key'] = Variable<String>(apiKey.value);
    }
    if (extraConfigJson.present) {
      map['extra_config_json'] = Variable<String>(extraConfigJson.value);
    }
    if (enabled.present) {
      map['enabled'] = Variable<bool>(enabled.value);
    }
    if (isConnected.present) {
      map['is_connected'] = Variable<bool>(isConnected.value);
    }
    if (lastVerifiedAt.present) {
      map['last_verified_at'] = Variable<int>(lastVerifiedAt.value);
    }
    if (lastError.present) {
      map['last_error'] = Variable<String>(lastError.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SpeechProviderConnectionsCompanion(')
          ..write('id: $id, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('kind: $kind, ')
          ..write('name: $name, ')
          ..write('endpointUrl: $endpointUrl, ')
          ..write('apiKey: $apiKey, ')
          ..write('extraConfigJson: $extraConfigJson, ')
          ..write('enabled: $enabled, ')
          ..write('isConnected: $isConnected, ')
          ..write('lastVerifiedAt: $lastVerifiedAt, ')
          ..write('lastError: $lastError, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $WorkspaceSpeechSettingsTableTable extends WorkspaceSpeechSettingsTable
    with
        TableInfo<
          $WorkspaceSpeechSettingsTableTable,
          WorkspaceSpeechSettingsRow
        > {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $WorkspaceSpeechSettingsTableTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _workspaceIdMeta = const VerificationMeta(
    'workspaceId',
  );
  @override
  late final GeneratedColumn<String> workspaceId = GeneratedColumn<String>(
    'workspace_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _defaultTtsConnectionIdMeta =
      const VerificationMeta('defaultTtsConnectionId');
  @override
  late final GeneratedColumn<String> defaultTtsConnectionId =
      GeneratedColumn<String>(
        'default_tts_connection_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _defaultSttConnectionIdMeta =
      const VerificationMeta('defaultSttConnectionId');
  @override
  late final GeneratedColumn<String> defaultSttConnectionId =
      GeneratedColumn<String>(
        'default_stt_connection_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _ttsVoiceIdMeta = const VerificationMeta(
    'ttsVoiceId',
  );
  @override
  late final GeneratedColumn<String> ttsVoiceId = GeneratedColumn<String>(
    'tts_voice_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _ttsLanguageMeta = const VerificationMeta(
    'ttsLanguage',
  );
  @override
  late final GeneratedColumn<String> ttsLanguage = GeneratedColumn<String>(
    'tts_language',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('en-US'),
  );
  static const VerificationMeta _ttsSpeedMeta = const VerificationMeta(
    'ttsSpeed',
  );
  @override
  late final GeneratedColumn<double> ttsSpeed = GeneratedColumn<double>(
    'tts_speed',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(1.0),
  );
  static const VerificationMeta _ttsPitchMeta = const VerificationMeta(
    'ttsPitch',
  );
  @override
  late final GeneratedColumn<double> ttsPitch = GeneratedColumn<double>(
    'tts_pitch',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(1.0),
  );
  static const VerificationMeta _ttsVolumeMeta = const VerificationMeta(
    'ttsVolume',
  );
  @override
  late final GeneratedColumn<double> ttsVolume = GeneratedColumn<double>(
    'tts_volume',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(1.0),
  );
  static const VerificationMeta _sttLanguageMeta = const VerificationMeta(
    'sttLanguage',
  );
  @override
  late final GeneratedColumn<String> sttLanguage = GeneratedColumn<String>(
    'stt_language',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('en'),
  );
  static const VerificationMeta _sttAutoDetectMeta = const VerificationMeta(
    'sttAutoDetect',
  );
  @override
  late final GeneratedColumn<bool> sttAutoDetect = GeneratedColumn<bool>(
    'stt_auto_detect',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("stt_auto_detect" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _sttMicrophoneIdMeta = const VerificationMeta(
    'sttMicrophoneId',
  );
  @override
  late final GeneratedColumn<String> sttMicrophoneId = GeneratedColumn<String>(
    'stt_microphone_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _autoSpeakResponsesMeta =
      const VerificationMeta('autoSpeakResponses');
  @override
  late final GeneratedColumn<bool> autoSpeakResponses = GeneratedColumn<bool>(
    'auto_speak_responses',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("auto_speak_responses" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _continuousVoiceModeMeta =
      const VerificationMeta('continuousVoiceMode');
  @override
  late final GeneratedColumn<bool> continuousVoiceMode = GeneratedColumn<bool>(
    'continuous_voice_mode',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("continuous_voice_mode" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    workspaceId,
    defaultTtsConnectionId,
    defaultSttConnectionId,
    ttsVoiceId,
    ttsLanguage,
    ttsSpeed,
    ttsPitch,
    ttsVolume,
    sttLanguage,
    sttAutoDetect,
    sttMicrophoneId,
    autoSpeakResponses,
    continuousVoiceMode,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'workspace_speech_settings_table';
  @override
  VerificationContext validateIntegrity(
    Insertable<WorkspaceSpeechSettingsRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('workspace_id')) {
      context.handle(
        _workspaceIdMeta,
        workspaceId.isAcceptableOrUnknown(
          data['workspace_id']!,
          _workspaceIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_workspaceIdMeta);
    }
    if (data.containsKey('default_tts_connection_id')) {
      context.handle(
        _defaultTtsConnectionIdMeta,
        defaultTtsConnectionId.isAcceptableOrUnknown(
          data['default_tts_connection_id']!,
          _defaultTtsConnectionIdMeta,
        ),
      );
    }
    if (data.containsKey('default_stt_connection_id')) {
      context.handle(
        _defaultSttConnectionIdMeta,
        defaultSttConnectionId.isAcceptableOrUnknown(
          data['default_stt_connection_id']!,
          _defaultSttConnectionIdMeta,
        ),
      );
    }
    if (data.containsKey('tts_voice_id')) {
      context.handle(
        _ttsVoiceIdMeta,
        ttsVoiceId.isAcceptableOrUnknown(
          data['tts_voice_id']!,
          _ttsVoiceIdMeta,
        ),
      );
    }
    if (data.containsKey('tts_language')) {
      context.handle(
        _ttsLanguageMeta,
        ttsLanguage.isAcceptableOrUnknown(
          data['tts_language']!,
          _ttsLanguageMeta,
        ),
      );
    }
    if (data.containsKey('tts_speed')) {
      context.handle(
        _ttsSpeedMeta,
        ttsSpeed.isAcceptableOrUnknown(data['tts_speed']!, _ttsSpeedMeta),
      );
    }
    if (data.containsKey('tts_pitch')) {
      context.handle(
        _ttsPitchMeta,
        ttsPitch.isAcceptableOrUnknown(data['tts_pitch']!, _ttsPitchMeta),
      );
    }
    if (data.containsKey('tts_volume')) {
      context.handle(
        _ttsVolumeMeta,
        ttsVolume.isAcceptableOrUnknown(data['tts_volume']!, _ttsVolumeMeta),
      );
    }
    if (data.containsKey('stt_language')) {
      context.handle(
        _sttLanguageMeta,
        sttLanguage.isAcceptableOrUnknown(
          data['stt_language']!,
          _sttLanguageMeta,
        ),
      );
    }
    if (data.containsKey('stt_auto_detect')) {
      context.handle(
        _sttAutoDetectMeta,
        sttAutoDetect.isAcceptableOrUnknown(
          data['stt_auto_detect']!,
          _sttAutoDetectMeta,
        ),
      );
    }
    if (data.containsKey('stt_microphone_id')) {
      context.handle(
        _sttMicrophoneIdMeta,
        sttMicrophoneId.isAcceptableOrUnknown(
          data['stt_microphone_id']!,
          _sttMicrophoneIdMeta,
        ),
      );
    }
    if (data.containsKey('auto_speak_responses')) {
      context.handle(
        _autoSpeakResponsesMeta,
        autoSpeakResponses.isAcceptableOrUnknown(
          data['auto_speak_responses']!,
          _autoSpeakResponsesMeta,
        ),
      );
    }
    if (data.containsKey('continuous_voice_mode')) {
      context.handle(
        _continuousVoiceModeMeta,
        continuousVoiceMode.isAcceptableOrUnknown(
          data['continuous_voice_mode']!,
          _continuousVoiceModeMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {workspaceId};
  @override
  WorkspaceSpeechSettingsRow map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return WorkspaceSpeechSettingsRow(
      workspaceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}workspace_id'],
      )!,
      defaultTtsConnectionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}default_tts_connection_id'],
      ),
      defaultSttConnectionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}default_stt_connection_id'],
      ),
      ttsVoiceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tts_voice_id'],
      )!,
      ttsLanguage: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tts_language'],
      )!,
      ttsSpeed: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}tts_speed'],
      )!,
      ttsPitch: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}tts_pitch'],
      )!,
      ttsVolume: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}tts_volume'],
      )!,
      sttLanguage: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}stt_language'],
      )!,
      sttAutoDetect: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}stt_auto_detect'],
      )!,
      sttMicrophoneId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}stt_microphone_id'],
      )!,
      autoSpeakResponses: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}auto_speak_responses'],
      )!,
      continuousVoiceMode: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}continuous_voice_mode'],
      )!,
    );
  }

  @override
  $WorkspaceSpeechSettingsTableTable createAlias(String alias) {
    return $WorkspaceSpeechSettingsTableTable(attachedDatabase, alias);
  }
}

class WorkspaceSpeechSettingsRow extends DataClass
    implements Insertable<WorkspaceSpeechSettingsRow> {
  final String workspaceId;
  final String? defaultTtsConnectionId;
  final String? defaultSttConnectionId;
  final String ttsVoiceId;
  final String ttsLanguage;
  final double ttsSpeed;
  final double ttsPitch;
  final double ttsVolume;
  final String sttLanguage;
  final bool sttAutoDetect;
  final String sttMicrophoneId;
  final bool autoSpeakResponses;
  final bool continuousVoiceMode;
  const WorkspaceSpeechSettingsRow({
    required this.workspaceId,
    this.defaultTtsConnectionId,
    this.defaultSttConnectionId,
    required this.ttsVoiceId,
    required this.ttsLanguage,
    required this.ttsSpeed,
    required this.ttsPitch,
    required this.ttsVolume,
    required this.sttLanguage,
    required this.sttAutoDetect,
    required this.sttMicrophoneId,
    required this.autoSpeakResponses,
    required this.continuousVoiceMode,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['workspace_id'] = Variable<String>(workspaceId);
    if (!nullToAbsent || defaultTtsConnectionId != null) {
      map['default_tts_connection_id'] = Variable<String>(
        defaultTtsConnectionId,
      );
    }
    if (!nullToAbsent || defaultSttConnectionId != null) {
      map['default_stt_connection_id'] = Variable<String>(
        defaultSttConnectionId,
      );
    }
    map['tts_voice_id'] = Variable<String>(ttsVoiceId);
    map['tts_language'] = Variable<String>(ttsLanguage);
    map['tts_speed'] = Variable<double>(ttsSpeed);
    map['tts_pitch'] = Variable<double>(ttsPitch);
    map['tts_volume'] = Variable<double>(ttsVolume);
    map['stt_language'] = Variable<String>(sttLanguage);
    map['stt_auto_detect'] = Variable<bool>(sttAutoDetect);
    map['stt_microphone_id'] = Variable<String>(sttMicrophoneId);
    map['auto_speak_responses'] = Variable<bool>(autoSpeakResponses);
    map['continuous_voice_mode'] = Variable<bool>(continuousVoiceMode);
    return map;
  }

  WorkspaceSpeechSettingsTableCompanion toCompanion(bool nullToAbsent) {
    return WorkspaceSpeechSettingsTableCompanion(
      workspaceId: Value(workspaceId),
      defaultTtsConnectionId: defaultTtsConnectionId == null && nullToAbsent
          ? const Value.absent()
          : Value(defaultTtsConnectionId),
      defaultSttConnectionId: defaultSttConnectionId == null && nullToAbsent
          ? const Value.absent()
          : Value(defaultSttConnectionId),
      ttsVoiceId: Value(ttsVoiceId),
      ttsLanguage: Value(ttsLanguage),
      ttsSpeed: Value(ttsSpeed),
      ttsPitch: Value(ttsPitch),
      ttsVolume: Value(ttsVolume),
      sttLanguage: Value(sttLanguage),
      sttAutoDetect: Value(sttAutoDetect),
      sttMicrophoneId: Value(sttMicrophoneId),
      autoSpeakResponses: Value(autoSpeakResponses),
      continuousVoiceMode: Value(continuousVoiceMode),
    );
  }

  factory WorkspaceSpeechSettingsRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return WorkspaceSpeechSettingsRow(
      workspaceId: serializer.fromJson<String>(json['workspaceId']),
      defaultTtsConnectionId: serializer.fromJson<String?>(
        json['defaultTtsConnectionId'],
      ),
      defaultSttConnectionId: serializer.fromJson<String?>(
        json['defaultSttConnectionId'],
      ),
      ttsVoiceId: serializer.fromJson<String>(json['ttsVoiceId']),
      ttsLanguage: serializer.fromJson<String>(json['ttsLanguage']),
      ttsSpeed: serializer.fromJson<double>(json['ttsSpeed']),
      ttsPitch: serializer.fromJson<double>(json['ttsPitch']),
      ttsVolume: serializer.fromJson<double>(json['ttsVolume']),
      sttLanguage: serializer.fromJson<String>(json['sttLanguage']),
      sttAutoDetect: serializer.fromJson<bool>(json['sttAutoDetect']),
      sttMicrophoneId: serializer.fromJson<String>(json['sttMicrophoneId']),
      autoSpeakResponses: serializer.fromJson<bool>(json['autoSpeakResponses']),
      continuousVoiceMode: serializer.fromJson<bool>(
        json['continuousVoiceMode'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'workspaceId': serializer.toJson<String>(workspaceId),
      'defaultTtsConnectionId': serializer.toJson<String?>(
        defaultTtsConnectionId,
      ),
      'defaultSttConnectionId': serializer.toJson<String?>(
        defaultSttConnectionId,
      ),
      'ttsVoiceId': serializer.toJson<String>(ttsVoiceId),
      'ttsLanguage': serializer.toJson<String>(ttsLanguage),
      'ttsSpeed': serializer.toJson<double>(ttsSpeed),
      'ttsPitch': serializer.toJson<double>(ttsPitch),
      'ttsVolume': serializer.toJson<double>(ttsVolume),
      'sttLanguage': serializer.toJson<String>(sttLanguage),
      'sttAutoDetect': serializer.toJson<bool>(sttAutoDetect),
      'sttMicrophoneId': serializer.toJson<String>(sttMicrophoneId),
      'autoSpeakResponses': serializer.toJson<bool>(autoSpeakResponses),
      'continuousVoiceMode': serializer.toJson<bool>(continuousVoiceMode),
    };
  }

  WorkspaceSpeechSettingsRow copyWith({
    String? workspaceId,
    Value<String?> defaultTtsConnectionId = const Value.absent(),
    Value<String?> defaultSttConnectionId = const Value.absent(),
    String? ttsVoiceId,
    String? ttsLanguage,
    double? ttsSpeed,
    double? ttsPitch,
    double? ttsVolume,
    String? sttLanguage,
    bool? sttAutoDetect,
    String? sttMicrophoneId,
    bool? autoSpeakResponses,
    bool? continuousVoiceMode,
  }) => WorkspaceSpeechSettingsRow(
    workspaceId: workspaceId ?? this.workspaceId,
    defaultTtsConnectionId: defaultTtsConnectionId.present
        ? defaultTtsConnectionId.value
        : this.defaultTtsConnectionId,
    defaultSttConnectionId: defaultSttConnectionId.present
        ? defaultSttConnectionId.value
        : this.defaultSttConnectionId,
    ttsVoiceId: ttsVoiceId ?? this.ttsVoiceId,
    ttsLanguage: ttsLanguage ?? this.ttsLanguage,
    ttsSpeed: ttsSpeed ?? this.ttsSpeed,
    ttsPitch: ttsPitch ?? this.ttsPitch,
    ttsVolume: ttsVolume ?? this.ttsVolume,
    sttLanguage: sttLanguage ?? this.sttLanguage,
    sttAutoDetect: sttAutoDetect ?? this.sttAutoDetect,
    sttMicrophoneId: sttMicrophoneId ?? this.sttMicrophoneId,
    autoSpeakResponses: autoSpeakResponses ?? this.autoSpeakResponses,
    continuousVoiceMode: continuousVoiceMode ?? this.continuousVoiceMode,
  );
  WorkspaceSpeechSettingsRow copyWithCompanion(
    WorkspaceSpeechSettingsTableCompanion data,
  ) {
    return WorkspaceSpeechSettingsRow(
      workspaceId: data.workspaceId.present
          ? data.workspaceId.value
          : this.workspaceId,
      defaultTtsConnectionId: data.defaultTtsConnectionId.present
          ? data.defaultTtsConnectionId.value
          : this.defaultTtsConnectionId,
      defaultSttConnectionId: data.defaultSttConnectionId.present
          ? data.defaultSttConnectionId.value
          : this.defaultSttConnectionId,
      ttsVoiceId: data.ttsVoiceId.present
          ? data.ttsVoiceId.value
          : this.ttsVoiceId,
      ttsLanguage: data.ttsLanguage.present
          ? data.ttsLanguage.value
          : this.ttsLanguage,
      ttsSpeed: data.ttsSpeed.present ? data.ttsSpeed.value : this.ttsSpeed,
      ttsPitch: data.ttsPitch.present ? data.ttsPitch.value : this.ttsPitch,
      ttsVolume: data.ttsVolume.present ? data.ttsVolume.value : this.ttsVolume,
      sttLanguage: data.sttLanguage.present
          ? data.sttLanguage.value
          : this.sttLanguage,
      sttAutoDetect: data.sttAutoDetect.present
          ? data.sttAutoDetect.value
          : this.sttAutoDetect,
      sttMicrophoneId: data.sttMicrophoneId.present
          ? data.sttMicrophoneId.value
          : this.sttMicrophoneId,
      autoSpeakResponses: data.autoSpeakResponses.present
          ? data.autoSpeakResponses.value
          : this.autoSpeakResponses,
      continuousVoiceMode: data.continuousVoiceMode.present
          ? data.continuousVoiceMode.value
          : this.continuousVoiceMode,
    );
  }

  @override
  String toString() {
    return (StringBuffer('WorkspaceSpeechSettingsRow(')
          ..write('workspaceId: $workspaceId, ')
          ..write('defaultTtsConnectionId: $defaultTtsConnectionId, ')
          ..write('defaultSttConnectionId: $defaultSttConnectionId, ')
          ..write('ttsVoiceId: $ttsVoiceId, ')
          ..write('ttsLanguage: $ttsLanguage, ')
          ..write('ttsSpeed: $ttsSpeed, ')
          ..write('ttsPitch: $ttsPitch, ')
          ..write('ttsVolume: $ttsVolume, ')
          ..write('sttLanguage: $sttLanguage, ')
          ..write('sttAutoDetect: $sttAutoDetect, ')
          ..write('sttMicrophoneId: $sttMicrophoneId, ')
          ..write('autoSpeakResponses: $autoSpeakResponses, ')
          ..write('continuousVoiceMode: $continuousVoiceMode')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    workspaceId,
    defaultTtsConnectionId,
    defaultSttConnectionId,
    ttsVoiceId,
    ttsLanguage,
    ttsSpeed,
    ttsPitch,
    ttsVolume,
    sttLanguage,
    sttAutoDetect,
    sttMicrophoneId,
    autoSpeakResponses,
    continuousVoiceMode,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is WorkspaceSpeechSettingsRow &&
          other.workspaceId == this.workspaceId &&
          other.defaultTtsConnectionId == this.defaultTtsConnectionId &&
          other.defaultSttConnectionId == this.defaultSttConnectionId &&
          other.ttsVoiceId == this.ttsVoiceId &&
          other.ttsLanguage == this.ttsLanguage &&
          other.ttsSpeed == this.ttsSpeed &&
          other.ttsPitch == this.ttsPitch &&
          other.ttsVolume == this.ttsVolume &&
          other.sttLanguage == this.sttLanguage &&
          other.sttAutoDetect == this.sttAutoDetect &&
          other.sttMicrophoneId == this.sttMicrophoneId &&
          other.autoSpeakResponses == this.autoSpeakResponses &&
          other.continuousVoiceMode == this.continuousVoiceMode);
}

class WorkspaceSpeechSettingsTableCompanion
    extends UpdateCompanion<WorkspaceSpeechSettingsRow> {
  final Value<String> workspaceId;
  final Value<String?> defaultTtsConnectionId;
  final Value<String?> defaultSttConnectionId;
  final Value<String> ttsVoiceId;
  final Value<String> ttsLanguage;
  final Value<double> ttsSpeed;
  final Value<double> ttsPitch;
  final Value<double> ttsVolume;
  final Value<String> sttLanguage;
  final Value<bool> sttAutoDetect;
  final Value<String> sttMicrophoneId;
  final Value<bool> autoSpeakResponses;
  final Value<bool> continuousVoiceMode;
  final Value<int> rowid;
  const WorkspaceSpeechSettingsTableCompanion({
    this.workspaceId = const Value.absent(),
    this.defaultTtsConnectionId = const Value.absent(),
    this.defaultSttConnectionId = const Value.absent(),
    this.ttsVoiceId = const Value.absent(),
    this.ttsLanguage = const Value.absent(),
    this.ttsSpeed = const Value.absent(),
    this.ttsPitch = const Value.absent(),
    this.ttsVolume = const Value.absent(),
    this.sttLanguage = const Value.absent(),
    this.sttAutoDetect = const Value.absent(),
    this.sttMicrophoneId = const Value.absent(),
    this.autoSpeakResponses = const Value.absent(),
    this.continuousVoiceMode = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  WorkspaceSpeechSettingsTableCompanion.insert({
    required String workspaceId,
    this.defaultTtsConnectionId = const Value.absent(),
    this.defaultSttConnectionId = const Value.absent(),
    this.ttsVoiceId = const Value.absent(),
    this.ttsLanguage = const Value.absent(),
    this.ttsSpeed = const Value.absent(),
    this.ttsPitch = const Value.absent(),
    this.ttsVolume = const Value.absent(),
    this.sttLanguage = const Value.absent(),
    this.sttAutoDetect = const Value.absent(),
    this.sttMicrophoneId = const Value.absent(),
    this.autoSpeakResponses = const Value.absent(),
    this.continuousVoiceMode = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : workspaceId = Value(workspaceId);
  static Insertable<WorkspaceSpeechSettingsRow> custom({
    Expression<String>? workspaceId,
    Expression<String>? defaultTtsConnectionId,
    Expression<String>? defaultSttConnectionId,
    Expression<String>? ttsVoiceId,
    Expression<String>? ttsLanguage,
    Expression<double>? ttsSpeed,
    Expression<double>? ttsPitch,
    Expression<double>? ttsVolume,
    Expression<String>? sttLanguage,
    Expression<bool>? sttAutoDetect,
    Expression<String>? sttMicrophoneId,
    Expression<bool>? autoSpeakResponses,
    Expression<bool>? continuousVoiceMode,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (workspaceId != null) 'workspace_id': workspaceId,
      if (defaultTtsConnectionId != null)
        'default_tts_connection_id': defaultTtsConnectionId,
      if (defaultSttConnectionId != null)
        'default_stt_connection_id': defaultSttConnectionId,
      if (ttsVoiceId != null) 'tts_voice_id': ttsVoiceId,
      if (ttsLanguage != null) 'tts_language': ttsLanguage,
      if (ttsSpeed != null) 'tts_speed': ttsSpeed,
      if (ttsPitch != null) 'tts_pitch': ttsPitch,
      if (ttsVolume != null) 'tts_volume': ttsVolume,
      if (sttLanguage != null) 'stt_language': sttLanguage,
      if (sttAutoDetect != null) 'stt_auto_detect': sttAutoDetect,
      if (sttMicrophoneId != null) 'stt_microphone_id': sttMicrophoneId,
      if (autoSpeakResponses != null)
        'auto_speak_responses': autoSpeakResponses,
      if (continuousVoiceMode != null)
        'continuous_voice_mode': continuousVoiceMode,
      if (rowid != null) 'rowid': rowid,
    });
  }

  WorkspaceSpeechSettingsTableCompanion copyWith({
    Value<String>? workspaceId,
    Value<String?>? defaultTtsConnectionId,
    Value<String?>? defaultSttConnectionId,
    Value<String>? ttsVoiceId,
    Value<String>? ttsLanguage,
    Value<double>? ttsSpeed,
    Value<double>? ttsPitch,
    Value<double>? ttsVolume,
    Value<String>? sttLanguage,
    Value<bool>? sttAutoDetect,
    Value<String>? sttMicrophoneId,
    Value<bool>? autoSpeakResponses,
    Value<bool>? continuousVoiceMode,
    Value<int>? rowid,
  }) {
    return WorkspaceSpeechSettingsTableCompanion(
      workspaceId: workspaceId ?? this.workspaceId,
      defaultTtsConnectionId:
          defaultTtsConnectionId ?? this.defaultTtsConnectionId,
      defaultSttConnectionId:
          defaultSttConnectionId ?? this.defaultSttConnectionId,
      ttsVoiceId: ttsVoiceId ?? this.ttsVoiceId,
      ttsLanguage: ttsLanguage ?? this.ttsLanguage,
      ttsSpeed: ttsSpeed ?? this.ttsSpeed,
      ttsPitch: ttsPitch ?? this.ttsPitch,
      ttsVolume: ttsVolume ?? this.ttsVolume,
      sttLanguage: sttLanguage ?? this.sttLanguage,
      sttAutoDetect: sttAutoDetect ?? this.sttAutoDetect,
      sttMicrophoneId: sttMicrophoneId ?? this.sttMicrophoneId,
      autoSpeakResponses: autoSpeakResponses ?? this.autoSpeakResponses,
      continuousVoiceMode: continuousVoiceMode ?? this.continuousVoiceMode,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (workspaceId.present) {
      map['workspace_id'] = Variable<String>(workspaceId.value);
    }
    if (defaultTtsConnectionId.present) {
      map['default_tts_connection_id'] = Variable<String>(
        defaultTtsConnectionId.value,
      );
    }
    if (defaultSttConnectionId.present) {
      map['default_stt_connection_id'] = Variable<String>(
        defaultSttConnectionId.value,
      );
    }
    if (ttsVoiceId.present) {
      map['tts_voice_id'] = Variable<String>(ttsVoiceId.value);
    }
    if (ttsLanguage.present) {
      map['tts_language'] = Variable<String>(ttsLanguage.value);
    }
    if (ttsSpeed.present) {
      map['tts_speed'] = Variable<double>(ttsSpeed.value);
    }
    if (ttsPitch.present) {
      map['tts_pitch'] = Variable<double>(ttsPitch.value);
    }
    if (ttsVolume.present) {
      map['tts_volume'] = Variable<double>(ttsVolume.value);
    }
    if (sttLanguage.present) {
      map['stt_language'] = Variable<String>(sttLanguage.value);
    }
    if (sttAutoDetect.present) {
      map['stt_auto_detect'] = Variable<bool>(sttAutoDetect.value);
    }
    if (sttMicrophoneId.present) {
      map['stt_microphone_id'] = Variable<String>(sttMicrophoneId.value);
    }
    if (autoSpeakResponses.present) {
      map['auto_speak_responses'] = Variable<bool>(autoSpeakResponses.value);
    }
    if (continuousVoiceMode.present) {
      map['continuous_voice_mode'] = Variable<bool>(continuousVoiceMode.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('WorkspaceSpeechSettingsTableCompanion(')
          ..write('workspaceId: $workspaceId, ')
          ..write('defaultTtsConnectionId: $defaultTtsConnectionId, ')
          ..write('defaultSttConnectionId: $defaultSttConnectionId, ')
          ..write('ttsVoiceId: $ttsVoiceId, ')
          ..write('ttsLanguage: $ttsLanguage, ')
          ..write('ttsSpeed: $ttsSpeed, ')
          ..write('ttsPitch: $ttsPitch, ')
          ..write('ttsVolume: $ttsVolume, ')
          ..write('sttLanguage: $sttLanguage, ')
          ..write('sttAutoDetect: $sttAutoDetect, ')
          ..write('sttMicrophoneId: $sttMicrophoneId, ')
          ..write('autoSpeakResponses: $autoSpeakResponses, ')
          ..write('continuousVoiceMode: $continuousVoiceMode, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $GeneratedMediaItemsTable extends GeneratedMediaItems
    with TableInfo<$GeneratedMediaItemsTable, GeneratedMediaRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $GeneratedMediaItemsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _workspaceIdMeta = const VerificationMeta(
    'workspaceId',
  );
  @override
  late final GeneratedColumn<String> workspaceId = GeneratedColumn<String>(
    'workspace_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modelIdMeta = const VerificationMeta(
    'modelId',
  );
  @override
  late final GeneratedColumn<String> modelId = GeneratedColumn<String>(
    'model_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _runtimeEndpointMeta = const VerificationMeta(
    'runtimeEndpoint',
  );
  @override
  late final GeneratedColumn<String> runtimeEndpoint = GeneratedColumn<String>(
    'runtime_endpoint',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _taskMeta = const VerificationMeta('task');
  @override
  late final GeneratedColumn<String> task = GeneratedColumn<String>(
    'task',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _promptMeta = const VerificationMeta('prompt');
  @override
  late final GeneratedColumn<String> prompt = GeneratedColumn<String>(
    'prompt',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _negativePromptMeta = const VerificationMeta(
    'negativePrompt',
  );
  @override
  late final GeneratedColumn<String> negativePrompt = GeneratedColumn<String>(
    'negative_prompt',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _filePathMeta = const VerificationMeta(
    'filePath',
  );
  @override
  late final GeneratedColumn<String> filePath = GeneratedColumn<String>(
    'file_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _mimeTypeMeta = const VerificationMeta(
    'mimeType',
  );
  @override
  late final GeneratedColumn<String> mimeType = GeneratedColumn<String>(
    'mime_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _widthMeta = const VerificationMeta('width');
  @override
  late final GeneratedColumn<int> width = GeneratedColumn<int>(
    'width',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(512),
  );
  static const VerificationMeta _heightMeta = const VerificationMeta('height');
  @override
  late final GeneratedColumn<int> height = GeneratedColumn<int>(
    'height',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(512),
  );
  static const VerificationMeta _durationSecondsMeta = const VerificationMeta(
    'durationSeconds',
  );
  @override
  late final GeneratedColumn<int> durationSeconds = GeneratedColumn<int>(
    'duration_seconds',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _fpsMeta = const VerificationMeta('fps');
  @override
  late final GeneratedColumn<int> fps = GeneratedColumn<int>(
    'fps',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _paramsJsonMeta = const VerificationMeta(
    'paramsJson',
  );
  @override
  late final GeneratedColumn<String> paramsJson = GeneratedColumn<String>(
    'params_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    workspaceId,
    modelId,
    runtimeEndpoint,
    task,
    prompt,
    negativePrompt,
    filePath,
    mimeType,
    width,
    height,
    durationSeconds,
    fps,
    paramsJson,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'generated_media_items';
  @override
  VerificationContext validateIntegrity(
    Insertable<GeneratedMediaRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('workspace_id')) {
      context.handle(
        _workspaceIdMeta,
        workspaceId.isAcceptableOrUnknown(
          data['workspace_id']!,
          _workspaceIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_workspaceIdMeta);
    }
    if (data.containsKey('model_id')) {
      context.handle(
        _modelIdMeta,
        modelId.isAcceptableOrUnknown(data['model_id']!, _modelIdMeta),
      );
    } else if (isInserting) {
      context.missing(_modelIdMeta);
    }
    if (data.containsKey('runtime_endpoint')) {
      context.handle(
        _runtimeEndpointMeta,
        runtimeEndpoint.isAcceptableOrUnknown(
          data['runtime_endpoint']!,
          _runtimeEndpointMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_runtimeEndpointMeta);
    }
    if (data.containsKey('task')) {
      context.handle(
        _taskMeta,
        task.isAcceptableOrUnknown(data['task']!, _taskMeta),
      );
    } else if (isInserting) {
      context.missing(_taskMeta);
    }
    if (data.containsKey('prompt')) {
      context.handle(
        _promptMeta,
        prompt.isAcceptableOrUnknown(data['prompt']!, _promptMeta),
      );
    } else if (isInserting) {
      context.missing(_promptMeta);
    }
    if (data.containsKey('negative_prompt')) {
      context.handle(
        _negativePromptMeta,
        negativePrompt.isAcceptableOrUnknown(
          data['negative_prompt']!,
          _negativePromptMeta,
        ),
      );
    }
    if (data.containsKey('file_path')) {
      context.handle(
        _filePathMeta,
        filePath.isAcceptableOrUnknown(data['file_path']!, _filePathMeta),
      );
    } else if (isInserting) {
      context.missing(_filePathMeta);
    }
    if (data.containsKey('mime_type')) {
      context.handle(
        _mimeTypeMeta,
        mimeType.isAcceptableOrUnknown(data['mime_type']!, _mimeTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_mimeTypeMeta);
    }
    if (data.containsKey('width')) {
      context.handle(
        _widthMeta,
        width.isAcceptableOrUnknown(data['width']!, _widthMeta),
      );
    }
    if (data.containsKey('height')) {
      context.handle(
        _heightMeta,
        height.isAcceptableOrUnknown(data['height']!, _heightMeta),
      );
    }
    if (data.containsKey('duration_seconds')) {
      context.handle(
        _durationSecondsMeta,
        durationSeconds.isAcceptableOrUnknown(
          data['duration_seconds']!,
          _durationSecondsMeta,
        ),
      );
    }
    if (data.containsKey('fps')) {
      context.handle(
        _fpsMeta,
        fps.isAcceptableOrUnknown(data['fps']!, _fpsMeta),
      );
    }
    if (data.containsKey('params_json')) {
      context.handle(
        _paramsJsonMeta,
        paramsJson.isAcceptableOrUnknown(data['params_json']!, _paramsJsonMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  GeneratedMediaRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return GeneratedMediaRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      workspaceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}workspace_id'],
      )!,
      modelId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model_id'],
      )!,
      runtimeEndpoint: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}runtime_endpoint'],
      )!,
      task: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}task'],
      )!,
      prompt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}prompt'],
      )!,
      negativePrompt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}negative_prompt'],
      )!,
      filePath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}file_path'],
      )!,
      mimeType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mime_type'],
      )!,
      width: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}width'],
      )!,
      height: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}height'],
      )!,
      durationSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_seconds'],
      )!,
      fps: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}fps'],
      )!,
      paramsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}params_json'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $GeneratedMediaItemsTable createAlias(String alias) {
    return $GeneratedMediaItemsTable(attachedDatabase, alias);
  }
}

class GeneratedMediaRow extends DataClass
    implements Insertable<GeneratedMediaRow> {
  final String id;
  final String workspaceId;
  final String modelId;
  final String runtimeEndpoint;
  final String task;
  final String prompt;
  final String negativePrompt;
  final String filePath;
  final String mimeType;
  final int width;
  final int height;
  final int durationSeconds;
  final int fps;
  final String paramsJson;
  final int createdAt;
  const GeneratedMediaRow({
    required this.id,
    required this.workspaceId,
    required this.modelId,
    required this.runtimeEndpoint,
    required this.task,
    required this.prompt,
    required this.negativePrompt,
    required this.filePath,
    required this.mimeType,
    required this.width,
    required this.height,
    required this.durationSeconds,
    required this.fps,
    required this.paramsJson,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['workspace_id'] = Variable<String>(workspaceId);
    map['model_id'] = Variable<String>(modelId);
    map['runtime_endpoint'] = Variable<String>(runtimeEndpoint);
    map['task'] = Variable<String>(task);
    map['prompt'] = Variable<String>(prompt);
    map['negative_prompt'] = Variable<String>(negativePrompt);
    map['file_path'] = Variable<String>(filePath);
    map['mime_type'] = Variable<String>(mimeType);
    map['width'] = Variable<int>(width);
    map['height'] = Variable<int>(height);
    map['duration_seconds'] = Variable<int>(durationSeconds);
    map['fps'] = Variable<int>(fps);
    map['params_json'] = Variable<String>(paramsJson);
    map['created_at'] = Variable<int>(createdAt);
    return map;
  }

  GeneratedMediaItemsCompanion toCompanion(bool nullToAbsent) {
    return GeneratedMediaItemsCompanion(
      id: Value(id),
      workspaceId: Value(workspaceId),
      modelId: Value(modelId),
      runtimeEndpoint: Value(runtimeEndpoint),
      task: Value(task),
      prompt: Value(prompt),
      negativePrompt: Value(negativePrompt),
      filePath: Value(filePath),
      mimeType: Value(mimeType),
      width: Value(width),
      height: Value(height),
      durationSeconds: Value(durationSeconds),
      fps: Value(fps),
      paramsJson: Value(paramsJson),
      createdAt: Value(createdAt),
    );
  }

  factory GeneratedMediaRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return GeneratedMediaRow(
      id: serializer.fromJson<String>(json['id']),
      workspaceId: serializer.fromJson<String>(json['workspaceId']),
      modelId: serializer.fromJson<String>(json['modelId']),
      runtimeEndpoint: serializer.fromJson<String>(json['runtimeEndpoint']),
      task: serializer.fromJson<String>(json['task']),
      prompt: serializer.fromJson<String>(json['prompt']),
      negativePrompt: serializer.fromJson<String>(json['negativePrompt']),
      filePath: serializer.fromJson<String>(json['filePath']),
      mimeType: serializer.fromJson<String>(json['mimeType']),
      width: serializer.fromJson<int>(json['width']),
      height: serializer.fromJson<int>(json['height']),
      durationSeconds: serializer.fromJson<int>(json['durationSeconds']),
      fps: serializer.fromJson<int>(json['fps']),
      paramsJson: serializer.fromJson<String>(json['paramsJson']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'workspaceId': serializer.toJson<String>(workspaceId),
      'modelId': serializer.toJson<String>(modelId),
      'runtimeEndpoint': serializer.toJson<String>(runtimeEndpoint),
      'task': serializer.toJson<String>(task),
      'prompt': serializer.toJson<String>(prompt),
      'negativePrompt': serializer.toJson<String>(negativePrompt),
      'filePath': serializer.toJson<String>(filePath),
      'mimeType': serializer.toJson<String>(mimeType),
      'width': serializer.toJson<int>(width),
      'height': serializer.toJson<int>(height),
      'durationSeconds': serializer.toJson<int>(durationSeconds),
      'fps': serializer.toJson<int>(fps),
      'paramsJson': serializer.toJson<String>(paramsJson),
      'createdAt': serializer.toJson<int>(createdAt),
    };
  }

  GeneratedMediaRow copyWith({
    String? id,
    String? workspaceId,
    String? modelId,
    String? runtimeEndpoint,
    String? task,
    String? prompt,
    String? negativePrompt,
    String? filePath,
    String? mimeType,
    int? width,
    int? height,
    int? durationSeconds,
    int? fps,
    String? paramsJson,
    int? createdAt,
  }) => GeneratedMediaRow(
    id: id ?? this.id,
    workspaceId: workspaceId ?? this.workspaceId,
    modelId: modelId ?? this.modelId,
    runtimeEndpoint: runtimeEndpoint ?? this.runtimeEndpoint,
    task: task ?? this.task,
    prompt: prompt ?? this.prompt,
    negativePrompt: negativePrompt ?? this.negativePrompt,
    filePath: filePath ?? this.filePath,
    mimeType: mimeType ?? this.mimeType,
    width: width ?? this.width,
    height: height ?? this.height,
    durationSeconds: durationSeconds ?? this.durationSeconds,
    fps: fps ?? this.fps,
    paramsJson: paramsJson ?? this.paramsJson,
    createdAt: createdAt ?? this.createdAt,
  );
  GeneratedMediaRow copyWithCompanion(GeneratedMediaItemsCompanion data) {
    return GeneratedMediaRow(
      id: data.id.present ? data.id.value : this.id,
      workspaceId: data.workspaceId.present
          ? data.workspaceId.value
          : this.workspaceId,
      modelId: data.modelId.present ? data.modelId.value : this.modelId,
      runtimeEndpoint: data.runtimeEndpoint.present
          ? data.runtimeEndpoint.value
          : this.runtimeEndpoint,
      task: data.task.present ? data.task.value : this.task,
      prompt: data.prompt.present ? data.prompt.value : this.prompt,
      negativePrompt: data.negativePrompt.present
          ? data.negativePrompt.value
          : this.negativePrompt,
      filePath: data.filePath.present ? data.filePath.value : this.filePath,
      mimeType: data.mimeType.present ? data.mimeType.value : this.mimeType,
      width: data.width.present ? data.width.value : this.width,
      height: data.height.present ? data.height.value : this.height,
      durationSeconds: data.durationSeconds.present
          ? data.durationSeconds.value
          : this.durationSeconds,
      fps: data.fps.present ? data.fps.value : this.fps,
      paramsJson: data.paramsJson.present
          ? data.paramsJson.value
          : this.paramsJson,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('GeneratedMediaRow(')
          ..write('id: $id, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('modelId: $modelId, ')
          ..write('runtimeEndpoint: $runtimeEndpoint, ')
          ..write('task: $task, ')
          ..write('prompt: $prompt, ')
          ..write('negativePrompt: $negativePrompt, ')
          ..write('filePath: $filePath, ')
          ..write('mimeType: $mimeType, ')
          ..write('width: $width, ')
          ..write('height: $height, ')
          ..write('durationSeconds: $durationSeconds, ')
          ..write('fps: $fps, ')
          ..write('paramsJson: $paramsJson, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    workspaceId,
    modelId,
    runtimeEndpoint,
    task,
    prompt,
    negativePrompt,
    filePath,
    mimeType,
    width,
    height,
    durationSeconds,
    fps,
    paramsJson,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is GeneratedMediaRow &&
          other.id == this.id &&
          other.workspaceId == this.workspaceId &&
          other.modelId == this.modelId &&
          other.runtimeEndpoint == this.runtimeEndpoint &&
          other.task == this.task &&
          other.prompt == this.prompt &&
          other.negativePrompt == this.negativePrompt &&
          other.filePath == this.filePath &&
          other.mimeType == this.mimeType &&
          other.width == this.width &&
          other.height == this.height &&
          other.durationSeconds == this.durationSeconds &&
          other.fps == this.fps &&
          other.paramsJson == this.paramsJson &&
          other.createdAt == this.createdAt);
}

class GeneratedMediaItemsCompanion extends UpdateCompanion<GeneratedMediaRow> {
  final Value<String> id;
  final Value<String> workspaceId;
  final Value<String> modelId;
  final Value<String> runtimeEndpoint;
  final Value<String> task;
  final Value<String> prompt;
  final Value<String> negativePrompt;
  final Value<String> filePath;
  final Value<String> mimeType;
  final Value<int> width;
  final Value<int> height;
  final Value<int> durationSeconds;
  final Value<int> fps;
  final Value<String> paramsJson;
  final Value<int> createdAt;
  final Value<int> rowid;
  const GeneratedMediaItemsCompanion({
    this.id = const Value.absent(),
    this.workspaceId = const Value.absent(),
    this.modelId = const Value.absent(),
    this.runtimeEndpoint = const Value.absent(),
    this.task = const Value.absent(),
    this.prompt = const Value.absent(),
    this.negativePrompt = const Value.absent(),
    this.filePath = const Value.absent(),
    this.mimeType = const Value.absent(),
    this.width = const Value.absent(),
    this.height = const Value.absent(),
    this.durationSeconds = const Value.absent(),
    this.fps = const Value.absent(),
    this.paramsJson = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  GeneratedMediaItemsCompanion.insert({
    required String id,
    required String workspaceId,
    required String modelId,
    required String runtimeEndpoint,
    required String task,
    required String prompt,
    this.negativePrompt = const Value.absent(),
    required String filePath,
    required String mimeType,
    this.width = const Value.absent(),
    this.height = const Value.absent(),
    this.durationSeconds = const Value.absent(),
    this.fps = const Value.absent(),
    this.paramsJson = const Value.absent(),
    required int createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       workspaceId = Value(workspaceId),
       modelId = Value(modelId),
       runtimeEndpoint = Value(runtimeEndpoint),
       task = Value(task),
       prompt = Value(prompt),
       filePath = Value(filePath),
       mimeType = Value(mimeType),
       createdAt = Value(createdAt);
  static Insertable<GeneratedMediaRow> custom({
    Expression<String>? id,
    Expression<String>? workspaceId,
    Expression<String>? modelId,
    Expression<String>? runtimeEndpoint,
    Expression<String>? task,
    Expression<String>? prompt,
    Expression<String>? negativePrompt,
    Expression<String>? filePath,
    Expression<String>? mimeType,
    Expression<int>? width,
    Expression<int>? height,
    Expression<int>? durationSeconds,
    Expression<int>? fps,
    Expression<String>? paramsJson,
    Expression<int>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (workspaceId != null) 'workspace_id': workspaceId,
      if (modelId != null) 'model_id': modelId,
      if (runtimeEndpoint != null) 'runtime_endpoint': runtimeEndpoint,
      if (task != null) 'task': task,
      if (prompt != null) 'prompt': prompt,
      if (negativePrompt != null) 'negative_prompt': negativePrompt,
      if (filePath != null) 'file_path': filePath,
      if (mimeType != null) 'mime_type': mimeType,
      if (width != null) 'width': width,
      if (height != null) 'height': height,
      if (durationSeconds != null) 'duration_seconds': durationSeconds,
      if (fps != null) 'fps': fps,
      if (paramsJson != null) 'params_json': paramsJson,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  GeneratedMediaItemsCompanion copyWith({
    Value<String>? id,
    Value<String>? workspaceId,
    Value<String>? modelId,
    Value<String>? runtimeEndpoint,
    Value<String>? task,
    Value<String>? prompt,
    Value<String>? negativePrompt,
    Value<String>? filePath,
    Value<String>? mimeType,
    Value<int>? width,
    Value<int>? height,
    Value<int>? durationSeconds,
    Value<int>? fps,
    Value<String>? paramsJson,
    Value<int>? createdAt,
    Value<int>? rowid,
  }) {
    return GeneratedMediaItemsCompanion(
      id: id ?? this.id,
      workspaceId: workspaceId ?? this.workspaceId,
      modelId: modelId ?? this.modelId,
      runtimeEndpoint: runtimeEndpoint ?? this.runtimeEndpoint,
      task: task ?? this.task,
      prompt: prompt ?? this.prompt,
      negativePrompt: negativePrompt ?? this.negativePrompt,
      filePath: filePath ?? this.filePath,
      mimeType: mimeType ?? this.mimeType,
      width: width ?? this.width,
      height: height ?? this.height,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      fps: fps ?? this.fps,
      paramsJson: paramsJson ?? this.paramsJson,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (workspaceId.present) {
      map['workspace_id'] = Variable<String>(workspaceId.value);
    }
    if (modelId.present) {
      map['model_id'] = Variable<String>(modelId.value);
    }
    if (runtimeEndpoint.present) {
      map['runtime_endpoint'] = Variable<String>(runtimeEndpoint.value);
    }
    if (task.present) {
      map['task'] = Variable<String>(task.value);
    }
    if (prompt.present) {
      map['prompt'] = Variable<String>(prompt.value);
    }
    if (negativePrompt.present) {
      map['negative_prompt'] = Variable<String>(negativePrompt.value);
    }
    if (filePath.present) {
      map['file_path'] = Variable<String>(filePath.value);
    }
    if (mimeType.present) {
      map['mime_type'] = Variable<String>(mimeType.value);
    }
    if (width.present) {
      map['width'] = Variable<int>(width.value);
    }
    if (height.present) {
      map['height'] = Variable<int>(height.value);
    }
    if (durationSeconds.present) {
      map['duration_seconds'] = Variable<int>(durationSeconds.value);
    }
    if (fps.present) {
      map['fps'] = Variable<int>(fps.value);
    }
    if (paramsJson.present) {
      map['params_json'] = Variable<String>(paramsJson.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('GeneratedMediaItemsCompanion(')
          ..write('id: $id, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('modelId: $modelId, ')
          ..write('runtimeEndpoint: $runtimeEndpoint, ')
          ..write('task: $task, ')
          ..write('prompt: $prompt, ')
          ..write('negativePrompt: $negativePrompt, ')
          ..write('filePath: $filePath, ')
          ..write('mimeType: $mimeType, ')
          ..write('width: $width, ')
          ..write('height: $height, ')
          ..write('durationSeconds: $durationSeconds, ')
          ..write('fps: $fps, ')
          ..write('paramsJson: $paramsJson, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AiUsageRecordsTable extends AiUsageRecords
    with TableInfo<$AiUsageRecordsTable, AiUsageRecordRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AiUsageRecordsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _workspaceIdMeta = const VerificationMeta(
    'workspaceId',
  );
  @override
  late final GeneratedColumn<String> workspaceId = GeneratedColumn<String>(
    'workspace_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _agentIdMeta = const VerificationMeta(
    'agentId',
  );
  @override
  late final GeneratedColumn<String> agentId = GeneratedColumn<String>(
    'agent_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _agentNameMeta = const VerificationMeta(
    'agentName',
  );
  @override
  late final GeneratedColumn<String> agentName = GeneratedColumn<String>(
    'agent_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _taskIdMeta = const VerificationMeta('taskId');
  @override
  late final GeneratedColumn<String> taskId = GeneratedColumn<String>(
    'task_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _taskTitleMeta = const VerificationMeta(
    'taskTitle',
  );
  @override
  late final GeneratedColumn<String> taskTitle = GeneratedColumn<String>(
    'task_title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _taskCategoryMeta = const VerificationMeta(
    'taskCategory',
  );
  @override
  late final GeneratedColumn<String> taskCategory = GeneratedColumn<String>(
    'task_category',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('agent_chat'),
  );
  static const VerificationMeta _messageIdMeta = const VerificationMeta(
    'messageId',
  );
  @override
  late final GeneratedColumn<String> messageId = GeneratedColumn<String>(
    'message_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _modelIdMeta = const VerificationMeta(
    'modelId',
  );
  @override
  late final GeneratedColumn<String> modelId = GeneratedColumn<String>(
    'model_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modelNameMeta = const VerificationMeta(
    'modelName',
  );
  @override
  late final GeneratedColumn<String> modelName = GeneratedColumn<String>(
    'model_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modelIdentifierMeta = const VerificationMeta(
    'modelIdentifier',
  );
  @override
  late final GeneratedColumn<String> modelIdentifier = GeneratedColumn<String>(
    'model_identifier',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _providerIdMeta = const VerificationMeta(
    'providerId',
  );
  @override
  late final GeneratedColumn<String> providerId = GeneratedColumn<String>(
    'provider_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _providerNameMeta = const VerificationMeta(
    'providerName',
  );
  @override
  late final GeneratedColumn<String> providerName = GeneratedColumn<String>(
    'provider_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _providerKindMeta = const VerificationMeta(
    'providerKind',
  );
  @override
  late final GeneratedColumn<String> providerKind = GeneratedColumn<String>(
    'provider_kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isLocalMeta = const VerificationMeta(
    'isLocal',
  );
  @override
  late final GeneratedColumn<bool> isLocal = GeneratedColumn<bool>(
    'is_local',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_local" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _iterationNumberMeta = const VerificationMeta(
    'iterationNumber',
  );
  @override
  late final GeneratedColumn<int> iterationNumber = GeneratedColumn<int>(
    'iteration_number',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _inputTokensMeta = const VerificationMeta(
    'inputTokens',
  );
  @override
  late final GeneratedColumn<int> inputTokens = GeneratedColumn<int>(
    'input_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _outputTokensMeta = const VerificationMeta(
    'outputTokens',
  );
  @override
  late final GeneratedColumn<int> outputTokens = GeneratedColumn<int>(
    'output_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _reasoningTokensMeta = const VerificationMeta(
    'reasoningTokens',
  );
  @override
  late final GeneratedColumn<int> reasoningTokens = GeneratedColumn<int>(
    'reasoning_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _cachedTokensMeta = const VerificationMeta(
    'cachedTokens',
  );
  @override
  late final GeneratedColumn<int> cachedTokens = GeneratedColumn<int>(
    'cached_tokens',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _imageCountMeta = const VerificationMeta(
    'imageCount',
  );
  @override
  late final GeneratedColumn<int> imageCount = GeneratedColumn<int>(
    'image_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _audioSecondsMeta = const VerificationMeta(
    'audioSeconds',
  );
  @override
  late final GeneratedColumn<double> audioSeconds = GeneratedColumn<double>(
    'audio_seconds',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _videoSecondsMeta = const VerificationMeta(
    'videoSeconds',
  );
  @override
  late final GeneratedColumn<double> videoSeconds = GeneratedColumn<double>(
    'video_seconds',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _toolCallsCountMeta = const VerificationMeta(
    'toolCallsCount',
  );
  @override
  late final GeneratedColumn<int> toolCallsCount = GeneratedColumn<int>(
    'tool_calls_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _toolNamesJsonMeta = const VerificationMeta(
    'toolNamesJson',
  );
  @override
  late final GeneratedColumn<String> toolNamesJson = GeneratedColumn<String>(
    'tool_names_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _toolCostUsdMeta = const VerificationMeta(
    'toolCostUsd',
  );
  @override
  late final GeneratedColumn<double> toolCostUsd = GeneratedColumn<double>(
    'tool_cost_usd',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _apiCostUsdMeta = const VerificationMeta(
    'apiCostUsd',
  );
  @override
  late final GeneratedColumn<double> apiCostUsd = GeneratedColumn<double>(
    'api_cost_usd',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _totalCostUsdMeta = const VerificationMeta(
    'totalCostUsd',
  );
  @override
  late final GeneratedColumn<double> totalCostUsd = GeneratedColumn<double>(
    'total_cost_usd',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _costSourceMeta = const VerificationMeta(
    'costSource',
  );
  @override
  late final GeneratedColumn<String> costSource = GeneratedColumn<String>(
    'cost_source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('unknown'),
  );
  static const VerificationMeta _usageSourceMeta = const VerificationMeta(
    'usageSource',
  );
  @override
  late final GeneratedColumn<String> usageSource = GeneratedColumn<String>(
    'usage_source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('unknown'),
  );
  static const VerificationMeta _pricingSnapshotJsonMeta =
      const VerificationMeta('pricingSnapshotJson');
  @override
  late final GeneratedColumn<String> pricingSnapshotJson =
      GeneratedColumn<String>(
        'pricing_snapshot_json',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('{}'),
      );
  static const VerificationMeta _durationMsMeta = const VerificationMeta(
    'durationMs',
  );
  @override
  late final GeneratedColumn<int> durationMs = GeneratedColumn<int>(
    'duration_ms',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('completed'),
  );
  static const VerificationMeta _errorMessageMeta = const VerificationMeta(
    'errorMessage',
  );
  @override
  late final GeneratedColumn<String> errorMessage = GeneratedColumn<String>(
    'error_message',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    workspaceId,
    agentId,
    agentName,
    taskId,
    taskTitle,
    taskCategory,
    messageId,
    modelId,
    modelName,
    modelIdentifier,
    providerId,
    providerName,
    providerKind,
    isLocal,
    iterationNumber,
    inputTokens,
    outputTokens,
    reasoningTokens,
    cachedTokens,
    imageCount,
    audioSeconds,
    videoSeconds,
    toolCallsCount,
    toolNamesJson,
    toolCostUsd,
    apiCostUsd,
    totalCostUsd,
    costSource,
    usageSource,
    pricingSnapshotJson,
    durationMs,
    status,
    errorMessage,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ai_usage_records';
  @override
  VerificationContext validateIntegrity(
    Insertable<AiUsageRecordRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('workspace_id')) {
      context.handle(
        _workspaceIdMeta,
        workspaceId.isAcceptableOrUnknown(
          data['workspace_id']!,
          _workspaceIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_workspaceIdMeta);
    }
    if (data.containsKey('agent_id')) {
      context.handle(
        _agentIdMeta,
        agentId.isAcceptableOrUnknown(data['agent_id']!, _agentIdMeta),
      );
    }
    if (data.containsKey('agent_name')) {
      context.handle(
        _agentNameMeta,
        agentName.isAcceptableOrUnknown(data['agent_name']!, _agentNameMeta),
      );
    }
    if (data.containsKey('task_id')) {
      context.handle(
        _taskIdMeta,
        taskId.isAcceptableOrUnknown(data['task_id']!, _taskIdMeta),
      );
    } else if (isInserting) {
      context.missing(_taskIdMeta);
    }
    if (data.containsKey('task_title')) {
      context.handle(
        _taskTitleMeta,
        taskTitle.isAcceptableOrUnknown(data['task_title']!, _taskTitleMeta),
      );
    }
    if (data.containsKey('task_category')) {
      context.handle(
        _taskCategoryMeta,
        taskCategory.isAcceptableOrUnknown(
          data['task_category']!,
          _taskCategoryMeta,
        ),
      );
    }
    if (data.containsKey('message_id')) {
      context.handle(
        _messageIdMeta,
        messageId.isAcceptableOrUnknown(data['message_id']!, _messageIdMeta),
      );
    }
    if (data.containsKey('model_id')) {
      context.handle(
        _modelIdMeta,
        modelId.isAcceptableOrUnknown(data['model_id']!, _modelIdMeta),
      );
    } else if (isInserting) {
      context.missing(_modelIdMeta);
    }
    if (data.containsKey('model_name')) {
      context.handle(
        _modelNameMeta,
        modelName.isAcceptableOrUnknown(data['model_name']!, _modelNameMeta),
      );
    } else if (isInserting) {
      context.missing(_modelNameMeta);
    }
    if (data.containsKey('model_identifier')) {
      context.handle(
        _modelIdentifierMeta,
        modelIdentifier.isAcceptableOrUnknown(
          data['model_identifier']!,
          _modelIdentifierMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_modelIdentifierMeta);
    }
    if (data.containsKey('provider_id')) {
      context.handle(
        _providerIdMeta,
        providerId.isAcceptableOrUnknown(data['provider_id']!, _providerIdMeta),
      );
    } else if (isInserting) {
      context.missing(_providerIdMeta);
    }
    if (data.containsKey('provider_name')) {
      context.handle(
        _providerNameMeta,
        providerName.isAcceptableOrUnknown(
          data['provider_name']!,
          _providerNameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_providerNameMeta);
    }
    if (data.containsKey('provider_kind')) {
      context.handle(
        _providerKindMeta,
        providerKind.isAcceptableOrUnknown(
          data['provider_kind']!,
          _providerKindMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_providerKindMeta);
    }
    if (data.containsKey('is_local')) {
      context.handle(
        _isLocalMeta,
        isLocal.isAcceptableOrUnknown(data['is_local']!, _isLocalMeta),
      );
    }
    if (data.containsKey('iteration_number')) {
      context.handle(
        _iterationNumberMeta,
        iterationNumber.isAcceptableOrUnknown(
          data['iteration_number']!,
          _iterationNumberMeta,
        ),
      );
    }
    if (data.containsKey('input_tokens')) {
      context.handle(
        _inputTokensMeta,
        inputTokens.isAcceptableOrUnknown(
          data['input_tokens']!,
          _inputTokensMeta,
        ),
      );
    }
    if (data.containsKey('output_tokens')) {
      context.handle(
        _outputTokensMeta,
        outputTokens.isAcceptableOrUnknown(
          data['output_tokens']!,
          _outputTokensMeta,
        ),
      );
    }
    if (data.containsKey('reasoning_tokens')) {
      context.handle(
        _reasoningTokensMeta,
        reasoningTokens.isAcceptableOrUnknown(
          data['reasoning_tokens']!,
          _reasoningTokensMeta,
        ),
      );
    }
    if (data.containsKey('cached_tokens')) {
      context.handle(
        _cachedTokensMeta,
        cachedTokens.isAcceptableOrUnknown(
          data['cached_tokens']!,
          _cachedTokensMeta,
        ),
      );
    }
    if (data.containsKey('image_count')) {
      context.handle(
        _imageCountMeta,
        imageCount.isAcceptableOrUnknown(data['image_count']!, _imageCountMeta),
      );
    }
    if (data.containsKey('audio_seconds')) {
      context.handle(
        _audioSecondsMeta,
        audioSeconds.isAcceptableOrUnknown(
          data['audio_seconds']!,
          _audioSecondsMeta,
        ),
      );
    }
    if (data.containsKey('video_seconds')) {
      context.handle(
        _videoSecondsMeta,
        videoSeconds.isAcceptableOrUnknown(
          data['video_seconds']!,
          _videoSecondsMeta,
        ),
      );
    }
    if (data.containsKey('tool_calls_count')) {
      context.handle(
        _toolCallsCountMeta,
        toolCallsCount.isAcceptableOrUnknown(
          data['tool_calls_count']!,
          _toolCallsCountMeta,
        ),
      );
    }
    if (data.containsKey('tool_names_json')) {
      context.handle(
        _toolNamesJsonMeta,
        toolNamesJson.isAcceptableOrUnknown(
          data['tool_names_json']!,
          _toolNamesJsonMeta,
        ),
      );
    }
    if (data.containsKey('tool_cost_usd')) {
      context.handle(
        _toolCostUsdMeta,
        toolCostUsd.isAcceptableOrUnknown(
          data['tool_cost_usd']!,
          _toolCostUsdMeta,
        ),
      );
    }
    if (data.containsKey('api_cost_usd')) {
      context.handle(
        _apiCostUsdMeta,
        apiCostUsd.isAcceptableOrUnknown(
          data['api_cost_usd']!,
          _apiCostUsdMeta,
        ),
      );
    }
    if (data.containsKey('total_cost_usd')) {
      context.handle(
        _totalCostUsdMeta,
        totalCostUsd.isAcceptableOrUnknown(
          data['total_cost_usd']!,
          _totalCostUsdMeta,
        ),
      );
    }
    if (data.containsKey('cost_source')) {
      context.handle(
        _costSourceMeta,
        costSource.isAcceptableOrUnknown(data['cost_source']!, _costSourceMeta),
      );
    }
    if (data.containsKey('usage_source')) {
      context.handle(
        _usageSourceMeta,
        usageSource.isAcceptableOrUnknown(
          data['usage_source']!,
          _usageSourceMeta,
        ),
      );
    }
    if (data.containsKey('pricing_snapshot_json')) {
      context.handle(
        _pricingSnapshotJsonMeta,
        pricingSnapshotJson.isAcceptableOrUnknown(
          data['pricing_snapshot_json']!,
          _pricingSnapshotJsonMeta,
        ),
      );
    }
    if (data.containsKey('duration_ms')) {
      context.handle(
        _durationMsMeta,
        durationMs.isAcceptableOrUnknown(data['duration_ms']!, _durationMsMeta),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('error_message')) {
      context.handle(
        _errorMessageMeta,
        errorMessage.isAcceptableOrUnknown(
          data['error_message']!,
          _errorMessageMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AiUsageRecordRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AiUsageRecordRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      workspaceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}workspace_id'],
      )!,
      agentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}agent_id'],
      ),
      agentName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}agent_name'],
      )!,
      taskId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}task_id'],
      )!,
      taskTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}task_title'],
      )!,
      taskCategory: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}task_category'],
      )!,
      messageId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}message_id'],
      ),
      modelId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model_id'],
      )!,
      modelName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model_name'],
      )!,
      modelIdentifier: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model_identifier'],
      )!,
      providerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}provider_id'],
      )!,
      providerName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}provider_name'],
      )!,
      providerKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}provider_kind'],
      )!,
      isLocal: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_local'],
      )!,
      iterationNumber: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}iteration_number'],
      )!,
      inputTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}input_tokens'],
      )!,
      outputTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}output_tokens'],
      )!,
      reasoningTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reasoning_tokens'],
      )!,
      cachedTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cached_tokens'],
      )!,
      imageCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}image_count'],
      )!,
      audioSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}audio_seconds'],
      )!,
      videoSeconds: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}video_seconds'],
      )!,
      toolCallsCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}tool_calls_count'],
      )!,
      toolNamesJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tool_names_json'],
      )!,
      toolCostUsd: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}tool_cost_usd'],
      )!,
      apiCostUsd: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}api_cost_usd'],
      )!,
      totalCostUsd: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}total_cost_usd'],
      )!,
      costSource: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cost_source'],
      )!,
      usageSource: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}usage_source'],
      )!,
      pricingSnapshotJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pricing_snapshot_json'],
      )!,
      durationMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_ms'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      errorMessage: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}error_message'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $AiUsageRecordsTable createAlias(String alias) {
    return $AiUsageRecordsTable(attachedDatabase, alias);
  }
}

class AiUsageRecordRow extends DataClass
    implements Insertable<AiUsageRecordRow> {
  final String id;
  final String workspaceId;
  final String? agentId;
  final String agentName;
  final String taskId;
  final String taskTitle;
  final String taskCategory;
  final String? messageId;
  final String modelId;
  final String modelName;
  final String modelIdentifier;
  final String providerId;
  final String providerName;
  final String providerKind;
  final bool isLocal;
  final int iterationNumber;
  final int inputTokens;
  final int outputTokens;
  final int reasoningTokens;
  final int cachedTokens;
  final int imageCount;
  final double audioSeconds;
  final double videoSeconds;
  final int toolCallsCount;
  final String toolNamesJson;
  final double toolCostUsd;
  final double apiCostUsd;
  final double totalCostUsd;
  final String costSource;
  final String usageSource;
  final String pricingSnapshotJson;
  final int durationMs;
  final String status;
  final String? errorMessage;
  final int createdAt;
  const AiUsageRecordRow({
    required this.id,
    required this.workspaceId,
    this.agentId,
    required this.agentName,
    required this.taskId,
    required this.taskTitle,
    required this.taskCategory,
    this.messageId,
    required this.modelId,
    required this.modelName,
    required this.modelIdentifier,
    required this.providerId,
    required this.providerName,
    required this.providerKind,
    required this.isLocal,
    required this.iterationNumber,
    required this.inputTokens,
    required this.outputTokens,
    required this.reasoningTokens,
    required this.cachedTokens,
    required this.imageCount,
    required this.audioSeconds,
    required this.videoSeconds,
    required this.toolCallsCount,
    required this.toolNamesJson,
    required this.toolCostUsd,
    required this.apiCostUsd,
    required this.totalCostUsd,
    required this.costSource,
    required this.usageSource,
    required this.pricingSnapshotJson,
    required this.durationMs,
    required this.status,
    this.errorMessage,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['workspace_id'] = Variable<String>(workspaceId);
    if (!nullToAbsent || agentId != null) {
      map['agent_id'] = Variable<String>(agentId);
    }
    map['agent_name'] = Variable<String>(agentName);
    map['task_id'] = Variable<String>(taskId);
    map['task_title'] = Variable<String>(taskTitle);
    map['task_category'] = Variable<String>(taskCategory);
    if (!nullToAbsent || messageId != null) {
      map['message_id'] = Variable<String>(messageId);
    }
    map['model_id'] = Variable<String>(modelId);
    map['model_name'] = Variable<String>(modelName);
    map['model_identifier'] = Variable<String>(modelIdentifier);
    map['provider_id'] = Variable<String>(providerId);
    map['provider_name'] = Variable<String>(providerName);
    map['provider_kind'] = Variable<String>(providerKind);
    map['is_local'] = Variable<bool>(isLocal);
    map['iteration_number'] = Variable<int>(iterationNumber);
    map['input_tokens'] = Variable<int>(inputTokens);
    map['output_tokens'] = Variable<int>(outputTokens);
    map['reasoning_tokens'] = Variable<int>(reasoningTokens);
    map['cached_tokens'] = Variable<int>(cachedTokens);
    map['image_count'] = Variable<int>(imageCount);
    map['audio_seconds'] = Variable<double>(audioSeconds);
    map['video_seconds'] = Variable<double>(videoSeconds);
    map['tool_calls_count'] = Variable<int>(toolCallsCount);
    map['tool_names_json'] = Variable<String>(toolNamesJson);
    map['tool_cost_usd'] = Variable<double>(toolCostUsd);
    map['api_cost_usd'] = Variable<double>(apiCostUsd);
    map['total_cost_usd'] = Variable<double>(totalCostUsd);
    map['cost_source'] = Variable<String>(costSource);
    map['usage_source'] = Variable<String>(usageSource);
    map['pricing_snapshot_json'] = Variable<String>(pricingSnapshotJson);
    map['duration_ms'] = Variable<int>(durationMs);
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || errorMessage != null) {
      map['error_message'] = Variable<String>(errorMessage);
    }
    map['created_at'] = Variable<int>(createdAt);
    return map;
  }

  AiUsageRecordsCompanion toCompanion(bool nullToAbsent) {
    return AiUsageRecordsCompanion(
      id: Value(id),
      workspaceId: Value(workspaceId),
      agentId: agentId == null && nullToAbsent
          ? const Value.absent()
          : Value(agentId),
      agentName: Value(agentName),
      taskId: Value(taskId),
      taskTitle: Value(taskTitle),
      taskCategory: Value(taskCategory),
      messageId: messageId == null && nullToAbsent
          ? const Value.absent()
          : Value(messageId),
      modelId: Value(modelId),
      modelName: Value(modelName),
      modelIdentifier: Value(modelIdentifier),
      providerId: Value(providerId),
      providerName: Value(providerName),
      providerKind: Value(providerKind),
      isLocal: Value(isLocal),
      iterationNumber: Value(iterationNumber),
      inputTokens: Value(inputTokens),
      outputTokens: Value(outputTokens),
      reasoningTokens: Value(reasoningTokens),
      cachedTokens: Value(cachedTokens),
      imageCount: Value(imageCount),
      audioSeconds: Value(audioSeconds),
      videoSeconds: Value(videoSeconds),
      toolCallsCount: Value(toolCallsCount),
      toolNamesJson: Value(toolNamesJson),
      toolCostUsd: Value(toolCostUsd),
      apiCostUsd: Value(apiCostUsd),
      totalCostUsd: Value(totalCostUsd),
      costSource: Value(costSource),
      usageSource: Value(usageSource),
      pricingSnapshotJson: Value(pricingSnapshotJson),
      durationMs: Value(durationMs),
      status: Value(status),
      errorMessage: errorMessage == null && nullToAbsent
          ? const Value.absent()
          : Value(errorMessage),
      createdAt: Value(createdAt),
    );
  }

  factory AiUsageRecordRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AiUsageRecordRow(
      id: serializer.fromJson<String>(json['id']),
      workspaceId: serializer.fromJson<String>(json['workspaceId']),
      agentId: serializer.fromJson<String?>(json['agentId']),
      agentName: serializer.fromJson<String>(json['agentName']),
      taskId: serializer.fromJson<String>(json['taskId']),
      taskTitle: serializer.fromJson<String>(json['taskTitle']),
      taskCategory: serializer.fromJson<String>(json['taskCategory']),
      messageId: serializer.fromJson<String?>(json['messageId']),
      modelId: serializer.fromJson<String>(json['modelId']),
      modelName: serializer.fromJson<String>(json['modelName']),
      modelIdentifier: serializer.fromJson<String>(json['modelIdentifier']),
      providerId: serializer.fromJson<String>(json['providerId']),
      providerName: serializer.fromJson<String>(json['providerName']),
      providerKind: serializer.fromJson<String>(json['providerKind']),
      isLocal: serializer.fromJson<bool>(json['isLocal']),
      iterationNumber: serializer.fromJson<int>(json['iterationNumber']),
      inputTokens: serializer.fromJson<int>(json['inputTokens']),
      outputTokens: serializer.fromJson<int>(json['outputTokens']),
      reasoningTokens: serializer.fromJson<int>(json['reasoningTokens']),
      cachedTokens: serializer.fromJson<int>(json['cachedTokens']),
      imageCount: serializer.fromJson<int>(json['imageCount']),
      audioSeconds: serializer.fromJson<double>(json['audioSeconds']),
      videoSeconds: serializer.fromJson<double>(json['videoSeconds']),
      toolCallsCount: serializer.fromJson<int>(json['toolCallsCount']),
      toolNamesJson: serializer.fromJson<String>(json['toolNamesJson']),
      toolCostUsd: serializer.fromJson<double>(json['toolCostUsd']),
      apiCostUsd: serializer.fromJson<double>(json['apiCostUsd']),
      totalCostUsd: serializer.fromJson<double>(json['totalCostUsd']),
      costSource: serializer.fromJson<String>(json['costSource']),
      usageSource: serializer.fromJson<String>(json['usageSource']),
      pricingSnapshotJson: serializer.fromJson<String>(
        json['pricingSnapshotJson'],
      ),
      durationMs: serializer.fromJson<int>(json['durationMs']),
      status: serializer.fromJson<String>(json['status']),
      errorMessage: serializer.fromJson<String?>(json['errorMessage']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'workspaceId': serializer.toJson<String>(workspaceId),
      'agentId': serializer.toJson<String?>(agentId),
      'agentName': serializer.toJson<String>(agentName),
      'taskId': serializer.toJson<String>(taskId),
      'taskTitle': serializer.toJson<String>(taskTitle),
      'taskCategory': serializer.toJson<String>(taskCategory),
      'messageId': serializer.toJson<String?>(messageId),
      'modelId': serializer.toJson<String>(modelId),
      'modelName': serializer.toJson<String>(modelName),
      'modelIdentifier': serializer.toJson<String>(modelIdentifier),
      'providerId': serializer.toJson<String>(providerId),
      'providerName': serializer.toJson<String>(providerName),
      'providerKind': serializer.toJson<String>(providerKind),
      'isLocal': serializer.toJson<bool>(isLocal),
      'iterationNumber': serializer.toJson<int>(iterationNumber),
      'inputTokens': serializer.toJson<int>(inputTokens),
      'outputTokens': serializer.toJson<int>(outputTokens),
      'reasoningTokens': serializer.toJson<int>(reasoningTokens),
      'cachedTokens': serializer.toJson<int>(cachedTokens),
      'imageCount': serializer.toJson<int>(imageCount),
      'audioSeconds': serializer.toJson<double>(audioSeconds),
      'videoSeconds': serializer.toJson<double>(videoSeconds),
      'toolCallsCount': serializer.toJson<int>(toolCallsCount),
      'toolNamesJson': serializer.toJson<String>(toolNamesJson),
      'toolCostUsd': serializer.toJson<double>(toolCostUsd),
      'apiCostUsd': serializer.toJson<double>(apiCostUsd),
      'totalCostUsd': serializer.toJson<double>(totalCostUsd),
      'costSource': serializer.toJson<String>(costSource),
      'usageSource': serializer.toJson<String>(usageSource),
      'pricingSnapshotJson': serializer.toJson<String>(pricingSnapshotJson),
      'durationMs': serializer.toJson<int>(durationMs),
      'status': serializer.toJson<String>(status),
      'errorMessage': serializer.toJson<String?>(errorMessage),
      'createdAt': serializer.toJson<int>(createdAt),
    };
  }

  AiUsageRecordRow copyWith({
    String? id,
    String? workspaceId,
    Value<String?> agentId = const Value.absent(),
    String? agentName,
    String? taskId,
    String? taskTitle,
    String? taskCategory,
    Value<String?> messageId = const Value.absent(),
    String? modelId,
    String? modelName,
    String? modelIdentifier,
    String? providerId,
    String? providerName,
    String? providerKind,
    bool? isLocal,
    int? iterationNumber,
    int? inputTokens,
    int? outputTokens,
    int? reasoningTokens,
    int? cachedTokens,
    int? imageCount,
    double? audioSeconds,
    double? videoSeconds,
    int? toolCallsCount,
    String? toolNamesJson,
    double? toolCostUsd,
    double? apiCostUsd,
    double? totalCostUsd,
    String? costSource,
    String? usageSource,
    String? pricingSnapshotJson,
    int? durationMs,
    String? status,
    Value<String?> errorMessage = const Value.absent(),
    int? createdAt,
  }) => AiUsageRecordRow(
    id: id ?? this.id,
    workspaceId: workspaceId ?? this.workspaceId,
    agentId: agentId.present ? agentId.value : this.agentId,
    agentName: agentName ?? this.agentName,
    taskId: taskId ?? this.taskId,
    taskTitle: taskTitle ?? this.taskTitle,
    taskCategory: taskCategory ?? this.taskCategory,
    messageId: messageId.present ? messageId.value : this.messageId,
    modelId: modelId ?? this.modelId,
    modelName: modelName ?? this.modelName,
    modelIdentifier: modelIdentifier ?? this.modelIdentifier,
    providerId: providerId ?? this.providerId,
    providerName: providerName ?? this.providerName,
    providerKind: providerKind ?? this.providerKind,
    isLocal: isLocal ?? this.isLocal,
    iterationNumber: iterationNumber ?? this.iterationNumber,
    inputTokens: inputTokens ?? this.inputTokens,
    outputTokens: outputTokens ?? this.outputTokens,
    reasoningTokens: reasoningTokens ?? this.reasoningTokens,
    cachedTokens: cachedTokens ?? this.cachedTokens,
    imageCount: imageCount ?? this.imageCount,
    audioSeconds: audioSeconds ?? this.audioSeconds,
    videoSeconds: videoSeconds ?? this.videoSeconds,
    toolCallsCount: toolCallsCount ?? this.toolCallsCount,
    toolNamesJson: toolNamesJson ?? this.toolNamesJson,
    toolCostUsd: toolCostUsd ?? this.toolCostUsd,
    apiCostUsd: apiCostUsd ?? this.apiCostUsd,
    totalCostUsd: totalCostUsd ?? this.totalCostUsd,
    costSource: costSource ?? this.costSource,
    usageSource: usageSource ?? this.usageSource,
    pricingSnapshotJson: pricingSnapshotJson ?? this.pricingSnapshotJson,
    durationMs: durationMs ?? this.durationMs,
    status: status ?? this.status,
    errorMessage: errorMessage.present ? errorMessage.value : this.errorMessage,
    createdAt: createdAt ?? this.createdAt,
  );
  AiUsageRecordRow copyWithCompanion(AiUsageRecordsCompanion data) {
    return AiUsageRecordRow(
      id: data.id.present ? data.id.value : this.id,
      workspaceId: data.workspaceId.present
          ? data.workspaceId.value
          : this.workspaceId,
      agentId: data.agentId.present ? data.agentId.value : this.agentId,
      agentName: data.agentName.present ? data.agentName.value : this.agentName,
      taskId: data.taskId.present ? data.taskId.value : this.taskId,
      taskTitle: data.taskTitle.present ? data.taskTitle.value : this.taskTitle,
      taskCategory: data.taskCategory.present
          ? data.taskCategory.value
          : this.taskCategory,
      messageId: data.messageId.present ? data.messageId.value : this.messageId,
      modelId: data.modelId.present ? data.modelId.value : this.modelId,
      modelName: data.modelName.present ? data.modelName.value : this.modelName,
      modelIdentifier: data.modelIdentifier.present
          ? data.modelIdentifier.value
          : this.modelIdentifier,
      providerId: data.providerId.present
          ? data.providerId.value
          : this.providerId,
      providerName: data.providerName.present
          ? data.providerName.value
          : this.providerName,
      providerKind: data.providerKind.present
          ? data.providerKind.value
          : this.providerKind,
      isLocal: data.isLocal.present ? data.isLocal.value : this.isLocal,
      iterationNumber: data.iterationNumber.present
          ? data.iterationNumber.value
          : this.iterationNumber,
      inputTokens: data.inputTokens.present
          ? data.inputTokens.value
          : this.inputTokens,
      outputTokens: data.outputTokens.present
          ? data.outputTokens.value
          : this.outputTokens,
      reasoningTokens: data.reasoningTokens.present
          ? data.reasoningTokens.value
          : this.reasoningTokens,
      cachedTokens: data.cachedTokens.present
          ? data.cachedTokens.value
          : this.cachedTokens,
      imageCount: data.imageCount.present
          ? data.imageCount.value
          : this.imageCount,
      audioSeconds: data.audioSeconds.present
          ? data.audioSeconds.value
          : this.audioSeconds,
      videoSeconds: data.videoSeconds.present
          ? data.videoSeconds.value
          : this.videoSeconds,
      toolCallsCount: data.toolCallsCount.present
          ? data.toolCallsCount.value
          : this.toolCallsCount,
      toolNamesJson: data.toolNamesJson.present
          ? data.toolNamesJson.value
          : this.toolNamesJson,
      toolCostUsd: data.toolCostUsd.present
          ? data.toolCostUsd.value
          : this.toolCostUsd,
      apiCostUsd: data.apiCostUsd.present
          ? data.apiCostUsd.value
          : this.apiCostUsd,
      totalCostUsd: data.totalCostUsd.present
          ? data.totalCostUsd.value
          : this.totalCostUsd,
      costSource: data.costSource.present
          ? data.costSource.value
          : this.costSource,
      usageSource: data.usageSource.present
          ? data.usageSource.value
          : this.usageSource,
      pricingSnapshotJson: data.pricingSnapshotJson.present
          ? data.pricingSnapshotJson.value
          : this.pricingSnapshotJson,
      durationMs: data.durationMs.present
          ? data.durationMs.value
          : this.durationMs,
      status: data.status.present ? data.status.value : this.status,
      errorMessage: data.errorMessage.present
          ? data.errorMessage.value
          : this.errorMessage,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AiUsageRecordRow(')
          ..write('id: $id, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('agentId: $agentId, ')
          ..write('agentName: $agentName, ')
          ..write('taskId: $taskId, ')
          ..write('taskTitle: $taskTitle, ')
          ..write('taskCategory: $taskCategory, ')
          ..write('messageId: $messageId, ')
          ..write('modelId: $modelId, ')
          ..write('modelName: $modelName, ')
          ..write('modelIdentifier: $modelIdentifier, ')
          ..write('providerId: $providerId, ')
          ..write('providerName: $providerName, ')
          ..write('providerKind: $providerKind, ')
          ..write('isLocal: $isLocal, ')
          ..write('iterationNumber: $iterationNumber, ')
          ..write('inputTokens: $inputTokens, ')
          ..write('outputTokens: $outputTokens, ')
          ..write('reasoningTokens: $reasoningTokens, ')
          ..write('cachedTokens: $cachedTokens, ')
          ..write('imageCount: $imageCount, ')
          ..write('audioSeconds: $audioSeconds, ')
          ..write('videoSeconds: $videoSeconds, ')
          ..write('toolCallsCount: $toolCallsCount, ')
          ..write('toolNamesJson: $toolNamesJson, ')
          ..write('toolCostUsd: $toolCostUsd, ')
          ..write('apiCostUsd: $apiCostUsd, ')
          ..write('totalCostUsd: $totalCostUsd, ')
          ..write('costSource: $costSource, ')
          ..write('usageSource: $usageSource, ')
          ..write('pricingSnapshotJson: $pricingSnapshotJson, ')
          ..write('durationMs: $durationMs, ')
          ..write('status: $status, ')
          ..write('errorMessage: $errorMessage, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    workspaceId,
    agentId,
    agentName,
    taskId,
    taskTitle,
    taskCategory,
    messageId,
    modelId,
    modelName,
    modelIdentifier,
    providerId,
    providerName,
    providerKind,
    isLocal,
    iterationNumber,
    inputTokens,
    outputTokens,
    reasoningTokens,
    cachedTokens,
    imageCount,
    audioSeconds,
    videoSeconds,
    toolCallsCount,
    toolNamesJson,
    toolCostUsd,
    apiCostUsd,
    totalCostUsd,
    costSource,
    usageSource,
    pricingSnapshotJson,
    durationMs,
    status,
    errorMessage,
    createdAt,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiUsageRecordRow &&
          other.id == this.id &&
          other.workspaceId == this.workspaceId &&
          other.agentId == this.agentId &&
          other.agentName == this.agentName &&
          other.taskId == this.taskId &&
          other.taskTitle == this.taskTitle &&
          other.taskCategory == this.taskCategory &&
          other.messageId == this.messageId &&
          other.modelId == this.modelId &&
          other.modelName == this.modelName &&
          other.modelIdentifier == this.modelIdentifier &&
          other.providerId == this.providerId &&
          other.providerName == this.providerName &&
          other.providerKind == this.providerKind &&
          other.isLocal == this.isLocal &&
          other.iterationNumber == this.iterationNumber &&
          other.inputTokens == this.inputTokens &&
          other.outputTokens == this.outputTokens &&
          other.reasoningTokens == this.reasoningTokens &&
          other.cachedTokens == this.cachedTokens &&
          other.imageCount == this.imageCount &&
          other.audioSeconds == this.audioSeconds &&
          other.videoSeconds == this.videoSeconds &&
          other.toolCallsCount == this.toolCallsCount &&
          other.toolNamesJson == this.toolNamesJson &&
          other.toolCostUsd == this.toolCostUsd &&
          other.apiCostUsd == this.apiCostUsd &&
          other.totalCostUsd == this.totalCostUsd &&
          other.costSource == this.costSource &&
          other.usageSource == this.usageSource &&
          other.pricingSnapshotJson == this.pricingSnapshotJson &&
          other.durationMs == this.durationMs &&
          other.status == this.status &&
          other.errorMessage == this.errorMessage &&
          other.createdAt == this.createdAt);
}

class AiUsageRecordsCompanion extends UpdateCompanion<AiUsageRecordRow> {
  final Value<String> id;
  final Value<String> workspaceId;
  final Value<String?> agentId;
  final Value<String> agentName;
  final Value<String> taskId;
  final Value<String> taskTitle;
  final Value<String> taskCategory;
  final Value<String?> messageId;
  final Value<String> modelId;
  final Value<String> modelName;
  final Value<String> modelIdentifier;
  final Value<String> providerId;
  final Value<String> providerName;
  final Value<String> providerKind;
  final Value<bool> isLocal;
  final Value<int> iterationNumber;
  final Value<int> inputTokens;
  final Value<int> outputTokens;
  final Value<int> reasoningTokens;
  final Value<int> cachedTokens;
  final Value<int> imageCount;
  final Value<double> audioSeconds;
  final Value<double> videoSeconds;
  final Value<int> toolCallsCount;
  final Value<String> toolNamesJson;
  final Value<double> toolCostUsd;
  final Value<double> apiCostUsd;
  final Value<double> totalCostUsd;
  final Value<String> costSource;
  final Value<String> usageSource;
  final Value<String> pricingSnapshotJson;
  final Value<int> durationMs;
  final Value<String> status;
  final Value<String?> errorMessage;
  final Value<int> createdAt;
  final Value<int> rowid;
  const AiUsageRecordsCompanion({
    this.id = const Value.absent(),
    this.workspaceId = const Value.absent(),
    this.agentId = const Value.absent(),
    this.agentName = const Value.absent(),
    this.taskId = const Value.absent(),
    this.taskTitle = const Value.absent(),
    this.taskCategory = const Value.absent(),
    this.messageId = const Value.absent(),
    this.modelId = const Value.absent(),
    this.modelName = const Value.absent(),
    this.modelIdentifier = const Value.absent(),
    this.providerId = const Value.absent(),
    this.providerName = const Value.absent(),
    this.providerKind = const Value.absent(),
    this.isLocal = const Value.absent(),
    this.iterationNumber = const Value.absent(),
    this.inputTokens = const Value.absent(),
    this.outputTokens = const Value.absent(),
    this.reasoningTokens = const Value.absent(),
    this.cachedTokens = const Value.absent(),
    this.imageCount = const Value.absent(),
    this.audioSeconds = const Value.absent(),
    this.videoSeconds = const Value.absent(),
    this.toolCallsCount = const Value.absent(),
    this.toolNamesJson = const Value.absent(),
    this.toolCostUsd = const Value.absent(),
    this.apiCostUsd = const Value.absent(),
    this.totalCostUsd = const Value.absent(),
    this.costSource = const Value.absent(),
    this.usageSource = const Value.absent(),
    this.pricingSnapshotJson = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.status = const Value.absent(),
    this.errorMessage = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AiUsageRecordsCompanion.insert({
    required String id,
    required String workspaceId,
    this.agentId = const Value.absent(),
    this.agentName = const Value.absent(),
    required String taskId,
    this.taskTitle = const Value.absent(),
    this.taskCategory = const Value.absent(),
    this.messageId = const Value.absent(),
    required String modelId,
    required String modelName,
    required String modelIdentifier,
    required String providerId,
    required String providerName,
    required String providerKind,
    this.isLocal = const Value.absent(),
    this.iterationNumber = const Value.absent(),
    this.inputTokens = const Value.absent(),
    this.outputTokens = const Value.absent(),
    this.reasoningTokens = const Value.absent(),
    this.cachedTokens = const Value.absent(),
    this.imageCount = const Value.absent(),
    this.audioSeconds = const Value.absent(),
    this.videoSeconds = const Value.absent(),
    this.toolCallsCount = const Value.absent(),
    this.toolNamesJson = const Value.absent(),
    this.toolCostUsd = const Value.absent(),
    this.apiCostUsd = const Value.absent(),
    this.totalCostUsd = const Value.absent(),
    this.costSource = const Value.absent(),
    this.usageSource = const Value.absent(),
    this.pricingSnapshotJson = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.status = const Value.absent(),
    this.errorMessage = const Value.absent(),
    required int createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       workspaceId = Value(workspaceId),
       taskId = Value(taskId),
       modelId = Value(modelId),
       modelName = Value(modelName),
       modelIdentifier = Value(modelIdentifier),
       providerId = Value(providerId),
       providerName = Value(providerName),
       providerKind = Value(providerKind),
       createdAt = Value(createdAt);
  static Insertable<AiUsageRecordRow> custom({
    Expression<String>? id,
    Expression<String>? workspaceId,
    Expression<String>? agentId,
    Expression<String>? agentName,
    Expression<String>? taskId,
    Expression<String>? taskTitle,
    Expression<String>? taskCategory,
    Expression<String>? messageId,
    Expression<String>? modelId,
    Expression<String>? modelName,
    Expression<String>? modelIdentifier,
    Expression<String>? providerId,
    Expression<String>? providerName,
    Expression<String>? providerKind,
    Expression<bool>? isLocal,
    Expression<int>? iterationNumber,
    Expression<int>? inputTokens,
    Expression<int>? outputTokens,
    Expression<int>? reasoningTokens,
    Expression<int>? cachedTokens,
    Expression<int>? imageCount,
    Expression<double>? audioSeconds,
    Expression<double>? videoSeconds,
    Expression<int>? toolCallsCount,
    Expression<String>? toolNamesJson,
    Expression<double>? toolCostUsd,
    Expression<double>? apiCostUsd,
    Expression<double>? totalCostUsd,
    Expression<String>? costSource,
    Expression<String>? usageSource,
    Expression<String>? pricingSnapshotJson,
    Expression<int>? durationMs,
    Expression<String>? status,
    Expression<String>? errorMessage,
    Expression<int>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (workspaceId != null) 'workspace_id': workspaceId,
      if (agentId != null) 'agent_id': agentId,
      if (agentName != null) 'agent_name': agentName,
      if (taskId != null) 'task_id': taskId,
      if (taskTitle != null) 'task_title': taskTitle,
      if (taskCategory != null) 'task_category': taskCategory,
      if (messageId != null) 'message_id': messageId,
      if (modelId != null) 'model_id': modelId,
      if (modelName != null) 'model_name': modelName,
      if (modelIdentifier != null) 'model_identifier': modelIdentifier,
      if (providerId != null) 'provider_id': providerId,
      if (providerName != null) 'provider_name': providerName,
      if (providerKind != null) 'provider_kind': providerKind,
      if (isLocal != null) 'is_local': isLocal,
      if (iterationNumber != null) 'iteration_number': iterationNumber,
      if (inputTokens != null) 'input_tokens': inputTokens,
      if (outputTokens != null) 'output_tokens': outputTokens,
      if (reasoningTokens != null) 'reasoning_tokens': reasoningTokens,
      if (cachedTokens != null) 'cached_tokens': cachedTokens,
      if (imageCount != null) 'image_count': imageCount,
      if (audioSeconds != null) 'audio_seconds': audioSeconds,
      if (videoSeconds != null) 'video_seconds': videoSeconds,
      if (toolCallsCount != null) 'tool_calls_count': toolCallsCount,
      if (toolNamesJson != null) 'tool_names_json': toolNamesJson,
      if (toolCostUsd != null) 'tool_cost_usd': toolCostUsd,
      if (apiCostUsd != null) 'api_cost_usd': apiCostUsd,
      if (totalCostUsd != null) 'total_cost_usd': totalCostUsd,
      if (costSource != null) 'cost_source': costSource,
      if (usageSource != null) 'usage_source': usageSource,
      if (pricingSnapshotJson != null)
        'pricing_snapshot_json': pricingSnapshotJson,
      if (durationMs != null) 'duration_ms': durationMs,
      if (status != null) 'status': status,
      if (errorMessage != null) 'error_message': errorMessage,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AiUsageRecordsCompanion copyWith({
    Value<String>? id,
    Value<String>? workspaceId,
    Value<String?>? agentId,
    Value<String>? agentName,
    Value<String>? taskId,
    Value<String>? taskTitle,
    Value<String>? taskCategory,
    Value<String?>? messageId,
    Value<String>? modelId,
    Value<String>? modelName,
    Value<String>? modelIdentifier,
    Value<String>? providerId,
    Value<String>? providerName,
    Value<String>? providerKind,
    Value<bool>? isLocal,
    Value<int>? iterationNumber,
    Value<int>? inputTokens,
    Value<int>? outputTokens,
    Value<int>? reasoningTokens,
    Value<int>? cachedTokens,
    Value<int>? imageCount,
    Value<double>? audioSeconds,
    Value<double>? videoSeconds,
    Value<int>? toolCallsCount,
    Value<String>? toolNamesJson,
    Value<double>? toolCostUsd,
    Value<double>? apiCostUsd,
    Value<double>? totalCostUsd,
    Value<String>? costSource,
    Value<String>? usageSource,
    Value<String>? pricingSnapshotJson,
    Value<int>? durationMs,
    Value<String>? status,
    Value<String?>? errorMessage,
    Value<int>? createdAt,
    Value<int>? rowid,
  }) {
    return AiUsageRecordsCompanion(
      id: id ?? this.id,
      workspaceId: workspaceId ?? this.workspaceId,
      agentId: agentId ?? this.agentId,
      agentName: agentName ?? this.agentName,
      taskId: taskId ?? this.taskId,
      taskTitle: taskTitle ?? this.taskTitle,
      taskCategory: taskCategory ?? this.taskCategory,
      messageId: messageId ?? this.messageId,
      modelId: modelId ?? this.modelId,
      modelName: modelName ?? this.modelName,
      modelIdentifier: modelIdentifier ?? this.modelIdentifier,
      providerId: providerId ?? this.providerId,
      providerName: providerName ?? this.providerName,
      providerKind: providerKind ?? this.providerKind,
      isLocal: isLocal ?? this.isLocal,
      iterationNumber: iterationNumber ?? this.iterationNumber,
      inputTokens: inputTokens ?? this.inputTokens,
      outputTokens: outputTokens ?? this.outputTokens,
      reasoningTokens: reasoningTokens ?? this.reasoningTokens,
      cachedTokens: cachedTokens ?? this.cachedTokens,
      imageCount: imageCount ?? this.imageCount,
      audioSeconds: audioSeconds ?? this.audioSeconds,
      videoSeconds: videoSeconds ?? this.videoSeconds,
      toolCallsCount: toolCallsCount ?? this.toolCallsCount,
      toolNamesJson: toolNamesJson ?? this.toolNamesJson,
      toolCostUsd: toolCostUsd ?? this.toolCostUsd,
      apiCostUsd: apiCostUsd ?? this.apiCostUsd,
      totalCostUsd: totalCostUsd ?? this.totalCostUsd,
      costSource: costSource ?? this.costSource,
      usageSource: usageSource ?? this.usageSource,
      pricingSnapshotJson: pricingSnapshotJson ?? this.pricingSnapshotJson,
      durationMs: durationMs ?? this.durationMs,
      status: status ?? this.status,
      errorMessage: errorMessage ?? this.errorMessage,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (workspaceId.present) {
      map['workspace_id'] = Variable<String>(workspaceId.value);
    }
    if (agentId.present) {
      map['agent_id'] = Variable<String>(agentId.value);
    }
    if (agentName.present) {
      map['agent_name'] = Variable<String>(agentName.value);
    }
    if (taskId.present) {
      map['task_id'] = Variable<String>(taskId.value);
    }
    if (taskTitle.present) {
      map['task_title'] = Variable<String>(taskTitle.value);
    }
    if (taskCategory.present) {
      map['task_category'] = Variable<String>(taskCategory.value);
    }
    if (messageId.present) {
      map['message_id'] = Variable<String>(messageId.value);
    }
    if (modelId.present) {
      map['model_id'] = Variable<String>(modelId.value);
    }
    if (modelName.present) {
      map['model_name'] = Variable<String>(modelName.value);
    }
    if (modelIdentifier.present) {
      map['model_identifier'] = Variable<String>(modelIdentifier.value);
    }
    if (providerId.present) {
      map['provider_id'] = Variable<String>(providerId.value);
    }
    if (providerName.present) {
      map['provider_name'] = Variable<String>(providerName.value);
    }
    if (providerKind.present) {
      map['provider_kind'] = Variable<String>(providerKind.value);
    }
    if (isLocal.present) {
      map['is_local'] = Variable<bool>(isLocal.value);
    }
    if (iterationNumber.present) {
      map['iteration_number'] = Variable<int>(iterationNumber.value);
    }
    if (inputTokens.present) {
      map['input_tokens'] = Variable<int>(inputTokens.value);
    }
    if (outputTokens.present) {
      map['output_tokens'] = Variable<int>(outputTokens.value);
    }
    if (reasoningTokens.present) {
      map['reasoning_tokens'] = Variable<int>(reasoningTokens.value);
    }
    if (cachedTokens.present) {
      map['cached_tokens'] = Variable<int>(cachedTokens.value);
    }
    if (imageCount.present) {
      map['image_count'] = Variable<int>(imageCount.value);
    }
    if (audioSeconds.present) {
      map['audio_seconds'] = Variable<double>(audioSeconds.value);
    }
    if (videoSeconds.present) {
      map['video_seconds'] = Variable<double>(videoSeconds.value);
    }
    if (toolCallsCount.present) {
      map['tool_calls_count'] = Variable<int>(toolCallsCount.value);
    }
    if (toolNamesJson.present) {
      map['tool_names_json'] = Variable<String>(toolNamesJson.value);
    }
    if (toolCostUsd.present) {
      map['tool_cost_usd'] = Variable<double>(toolCostUsd.value);
    }
    if (apiCostUsd.present) {
      map['api_cost_usd'] = Variable<double>(apiCostUsd.value);
    }
    if (totalCostUsd.present) {
      map['total_cost_usd'] = Variable<double>(totalCostUsd.value);
    }
    if (costSource.present) {
      map['cost_source'] = Variable<String>(costSource.value);
    }
    if (usageSource.present) {
      map['usage_source'] = Variable<String>(usageSource.value);
    }
    if (pricingSnapshotJson.present) {
      map['pricing_snapshot_json'] = Variable<String>(
        pricingSnapshotJson.value,
      );
    }
    if (durationMs.present) {
      map['duration_ms'] = Variable<int>(durationMs.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (errorMessage.present) {
      map['error_message'] = Variable<String>(errorMessage.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AiUsageRecordsCompanion(')
          ..write('id: $id, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('agentId: $agentId, ')
          ..write('agentName: $agentName, ')
          ..write('taskId: $taskId, ')
          ..write('taskTitle: $taskTitle, ')
          ..write('taskCategory: $taskCategory, ')
          ..write('messageId: $messageId, ')
          ..write('modelId: $modelId, ')
          ..write('modelName: $modelName, ')
          ..write('modelIdentifier: $modelIdentifier, ')
          ..write('providerId: $providerId, ')
          ..write('providerName: $providerName, ')
          ..write('providerKind: $providerKind, ')
          ..write('isLocal: $isLocal, ')
          ..write('iterationNumber: $iterationNumber, ')
          ..write('inputTokens: $inputTokens, ')
          ..write('outputTokens: $outputTokens, ')
          ..write('reasoningTokens: $reasoningTokens, ')
          ..write('cachedTokens: $cachedTokens, ')
          ..write('imageCount: $imageCount, ')
          ..write('audioSeconds: $audioSeconds, ')
          ..write('videoSeconds: $videoSeconds, ')
          ..write('toolCallsCount: $toolCallsCount, ')
          ..write('toolNamesJson: $toolNamesJson, ')
          ..write('toolCostUsd: $toolCostUsd, ')
          ..write('apiCostUsd: $apiCostUsd, ')
          ..write('totalCostUsd: $totalCostUsd, ')
          ..write('costSource: $costSource, ')
          ..write('usageSource: $usageSource, ')
          ..write('pricingSnapshotJson: $pricingSnapshotJson, ')
          ..write('durationMs: $durationMs, ')
          ..write('status: $status, ')
          ..write('errorMessage: $errorMessage, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ModelPricingRatesTable extends ModelPricingRates
    with TableInfo<$ModelPricingRatesTable, ModelPricingRateRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ModelPricingRatesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _providerKindMeta = const VerificationMeta(
    'providerKind',
  );
  @override
  late final GeneratedColumn<String> providerKind = GeneratedColumn<String>(
    'provider_kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _modelPatternMeta = const VerificationMeta(
    'modelPattern',
  );
  @override
  late final GeneratedColumn<String> modelPattern = GeneratedColumn<String>(
    'model_pattern',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _inputPer1MTokensUsdMeta =
      const VerificationMeta('inputPer1MTokensUsd');
  @override
  late final GeneratedColumn<double> inputPer1MTokensUsd =
      GeneratedColumn<double>(
        'input_per1_m_tokens_usd',
        aliasedName,
        false,
        type: DriftSqlType.double,
        requiredDuringInsert: false,
        defaultValue: const Constant(0.0),
      );
  static const VerificationMeta _outputPer1MTokensUsdMeta =
      const VerificationMeta('outputPer1MTokensUsd');
  @override
  late final GeneratedColumn<double> outputPer1MTokensUsd =
      GeneratedColumn<double>(
        'output_per1_m_tokens_usd',
        aliasedName,
        false,
        type: DriftSqlType.double,
        requiredDuringInsert: false,
        defaultValue: const Constant(0.0),
      );
  static const VerificationMeta _cachedInputPer1MTokensUsdMeta =
      const VerificationMeta('cachedInputPer1MTokensUsd');
  @override
  late final GeneratedColumn<double> cachedInputPer1MTokensUsd =
      GeneratedColumn<double>(
        'cached_input_per1_m_tokens_usd',
        aliasedName,
        false,
        type: DriftSqlType.double,
        requiredDuringInsert: false,
        defaultValue: const Constant(0.0),
      );
  static const VerificationMeta _reasoningPer1MTokensUsdMeta =
      const VerificationMeta('reasoningPer1MTokensUsd');
  @override
  late final GeneratedColumn<double> reasoningPer1MTokensUsd =
      GeneratedColumn<double>(
        'reasoning_per1_m_tokens_usd',
        aliasedName,
        false,
        type: DriftSqlType.double,
        requiredDuringInsert: false,
        defaultValue: const Constant(0.0),
      );
  static const VerificationMeta _imageCostUsdMeta = const VerificationMeta(
    'imageCostUsd',
  );
  @override
  late final GeneratedColumn<double> imageCostUsd = GeneratedColumn<double>(
    'image_cost_usd',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _audioPerMinuteUsdMeta = const VerificationMeta(
    'audioPerMinuteUsd',
  );
  @override
  late final GeneratedColumn<double> audioPerMinuteUsd =
      GeneratedColumn<double>(
        'audio_per_minute_usd',
        aliasedName,
        false,
        type: DriftSqlType.double,
        requiredDuringInsert: false,
        defaultValue: const Constant(0.0),
      );
  static const VerificationMeta _videoPerSecondUsdMeta = const VerificationMeta(
    'videoPerSecondUsd',
  );
  @override
  late final GeneratedColumn<double> videoPerSecondUsd =
      GeneratedColumn<double>(
        'video_per_second_usd',
        aliasedName,
        false,
        type: DriftSqlType.double,
        requiredDuringInsert: false,
        defaultValue: const Constant(0.0),
      );
  static const VerificationMeta _toolCallCostUsdMeta = const VerificationMeta(
    'toolCallCostUsd',
  );
  @override
  late final GeneratedColumn<double> toolCallCostUsd = GeneratedColumn<double>(
    'tool_call_cost_usd',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _localComputePer1MTokensUsdMeta =
      const VerificationMeta('localComputePer1MTokensUsd');
  @override
  late final GeneratedColumn<double> localComputePer1MTokensUsd =
      GeneratedColumn<double>(
        'local_compute_per1_m_tokens_usd',
        aliasedName,
        false,
        type: DriftSqlType.double,
        requiredDuringInsert: false,
        defaultValue: const Constant(0.0),
      );
  static const VerificationMeta _effectiveFromMeta = const VerificationMeta(
    'effectiveFrom',
  );
  @override
  late final GeneratedColumn<int> effectiveFrom = GeneratedColumn<int>(
    'effective_from',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _notesMeta = const VerificationMeta('notes');
  @override
  late final GeneratedColumn<String> notes = GeneratedColumn<String>(
    'notes',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    providerKind,
    modelPattern,
    inputPer1MTokensUsd,
    outputPer1MTokensUsd,
    cachedInputPer1MTokensUsd,
    reasoningPer1MTokensUsd,
    imageCostUsd,
    audioPerMinuteUsd,
    videoPerSecondUsd,
    toolCallCostUsd,
    localComputePer1MTokensUsd,
    effectiveFrom,
    notes,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'model_pricing_rates';
  @override
  VerificationContext validateIntegrity(
    Insertable<ModelPricingRateRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('provider_kind')) {
      context.handle(
        _providerKindMeta,
        providerKind.isAcceptableOrUnknown(
          data['provider_kind']!,
          _providerKindMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_providerKindMeta);
    }
    if (data.containsKey('model_pattern')) {
      context.handle(
        _modelPatternMeta,
        modelPattern.isAcceptableOrUnknown(
          data['model_pattern']!,
          _modelPatternMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_modelPatternMeta);
    }
    if (data.containsKey('input_per1_m_tokens_usd')) {
      context.handle(
        _inputPer1MTokensUsdMeta,
        inputPer1MTokensUsd.isAcceptableOrUnknown(
          data['input_per1_m_tokens_usd']!,
          _inputPer1MTokensUsdMeta,
        ),
      );
    }
    if (data.containsKey('output_per1_m_tokens_usd')) {
      context.handle(
        _outputPer1MTokensUsdMeta,
        outputPer1MTokensUsd.isAcceptableOrUnknown(
          data['output_per1_m_tokens_usd']!,
          _outputPer1MTokensUsdMeta,
        ),
      );
    }
    if (data.containsKey('cached_input_per1_m_tokens_usd')) {
      context.handle(
        _cachedInputPer1MTokensUsdMeta,
        cachedInputPer1MTokensUsd.isAcceptableOrUnknown(
          data['cached_input_per1_m_tokens_usd']!,
          _cachedInputPer1MTokensUsdMeta,
        ),
      );
    }
    if (data.containsKey('reasoning_per1_m_tokens_usd')) {
      context.handle(
        _reasoningPer1MTokensUsdMeta,
        reasoningPer1MTokensUsd.isAcceptableOrUnknown(
          data['reasoning_per1_m_tokens_usd']!,
          _reasoningPer1MTokensUsdMeta,
        ),
      );
    }
    if (data.containsKey('image_cost_usd')) {
      context.handle(
        _imageCostUsdMeta,
        imageCostUsd.isAcceptableOrUnknown(
          data['image_cost_usd']!,
          _imageCostUsdMeta,
        ),
      );
    }
    if (data.containsKey('audio_per_minute_usd')) {
      context.handle(
        _audioPerMinuteUsdMeta,
        audioPerMinuteUsd.isAcceptableOrUnknown(
          data['audio_per_minute_usd']!,
          _audioPerMinuteUsdMeta,
        ),
      );
    }
    if (data.containsKey('video_per_second_usd')) {
      context.handle(
        _videoPerSecondUsdMeta,
        videoPerSecondUsd.isAcceptableOrUnknown(
          data['video_per_second_usd']!,
          _videoPerSecondUsdMeta,
        ),
      );
    }
    if (data.containsKey('tool_call_cost_usd')) {
      context.handle(
        _toolCallCostUsdMeta,
        toolCallCostUsd.isAcceptableOrUnknown(
          data['tool_call_cost_usd']!,
          _toolCallCostUsdMeta,
        ),
      );
    }
    if (data.containsKey('local_compute_per1_m_tokens_usd')) {
      context.handle(
        _localComputePer1MTokensUsdMeta,
        localComputePer1MTokensUsd.isAcceptableOrUnknown(
          data['local_compute_per1_m_tokens_usd']!,
          _localComputePer1MTokensUsdMeta,
        ),
      );
    }
    if (data.containsKey('effective_from')) {
      context.handle(
        _effectiveFromMeta,
        effectiveFrom.isAcceptableOrUnknown(
          data['effective_from']!,
          _effectiveFromMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_effectiveFromMeta);
    }
    if (data.containsKey('notes')) {
      context.handle(
        _notesMeta,
        notes.isAcceptableOrUnknown(data['notes']!, _notesMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ModelPricingRateRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ModelPricingRateRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      providerKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}provider_kind'],
      )!,
      modelPattern: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}model_pattern'],
      )!,
      inputPer1MTokensUsd: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}input_per1_m_tokens_usd'],
      )!,
      outputPer1MTokensUsd: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}output_per1_m_tokens_usd'],
      )!,
      cachedInputPer1MTokensUsd: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}cached_input_per1_m_tokens_usd'],
      )!,
      reasoningPer1MTokensUsd: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}reasoning_per1_m_tokens_usd'],
      )!,
      imageCostUsd: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}image_cost_usd'],
      )!,
      audioPerMinuteUsd: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}audio_per_minute_usd'],
      )!,
      videoPerSecondUsd: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}video_per_second_usd'],
      )!,
      toolCallCostUsd: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}tool_call_cost_usd'],
      )!,
      localComputePer1MTokensUsd: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}local_compute_per1_m_tokens_usd'],
      )!,
      effectiveFrom: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}effective_from'],
      )!,
      notes: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}notes'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $ModelPricingRatesTable createAlias(String alias) {
    return $ModelPricingRatesTable(attachedDatabase, alias);
  }
}

class ModelPricingRateRow extends DataClass
    implements Insertable<ModelPricingRateRow> {
  final String id;
  final String providerKind;
  final String modelPattern;
  final double inputPer1MTokensUsd;
  final double outputPer1MTokensUsd;
  final double cachedInputPer1MTokensUsd;
  final double reasoningPer1MTokensUsd;
  final double imageCostUsd;
  final double audioPerMinuteUsd;
  final double videoPerSecondUsd;
  final double toolCallCostUsd;
  final double localComputePer1MTokensUsd;
  final int effectiveFrom;
  final String notes;
  final int updatedAt;
  const ModelPricingRateRow({
    required this.id,
    required this.providerKind,
    required this.modelPattern,
    required this.inputPer1MTokensUsd,
    required this.outputPer1MTokensUsd,
    required this.cachedInputPer1MTokensUsd,
    required this.reasoningPer1MTokensUsd,
    required this.imageCostUsd,
    required this.audioPerMinuteUsd,
    required this.videoPerSecondUsd,
    required this.toolCallCostUsd,
    required this.localComputePer1MTokensUsd,
    required this.effectiveFrom,
    required this.notes,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['provider_kind'] = Variable<String>(providerKind);
    map['model_pattern'] = Variable<String>(modelPattern);
    map['input_per1_m_tokens_usd'] = Variable<double>(inputPer1MTokensUsd);
    map['output_per1_m_tokens_usd'] = Variable<double>(outputPer1MTokensUsd);
    map['cached_input_per1_m_tokens_usd'] = Variable<double>(
      cachedInputPer1MTokensUsd,
    );
    map['reasoning_per1_m_tokens_usd'] = Variable<double>(
      reasoningPer1MTokensUsd,
    );
    map['image_cost_usd'] = Variable<double>(imageCostUsd);
    map['audio_per_minute_usd'] = Variable<double>(audioPerMinuteUsd);
    map['video_per_second_usd'] = Variable<double>(videoPerSecondUsd);
    map['tool_call_cost_usd'] = Variable<double>(toolCallCostUsd);
    map['local_compute_per1_m_tokens_usd'] = Variable<double>(
      localComputePer1MTokensUsd,
    );
    map['effective_from'] = Variable<int>(effectiveFrom);
    map['notes'] = Variable<String>(notes);
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  ModelPricingRatesCompanion toCompanion(bool nullToAbsent) {
    return ModelPricingRatesCompanion(
      id: Value(id),
      providerKind: Value(providerKind),
      modelPattern: Value(modelPattern),
      inputPer1MTokensUsd: Value(inputPer1MTokensUsd),
      outputPer1MTokensUsd: Value(outputPer1MTokensUsd),
      cachedInputPer1MTokensUsd: Value(cachedInputPer1MTokensUsd),
      reasoningPer1MTokensUsd: Value(reasoningPer1MTokensUsd),
      imageCostUsd: Value(imageCostUsd),
      audioPerMinuteUsd: Value(audioPerMinuteUsd),
      videoPerSecondUsd: Value(videoPerSecondUsd),
      toolCallCostUsd: Value(toolCallCostUsd),
      localComputePer1MTokensUsd: Value(localComputePer1MTokensUsd),
      effectiveFrom: Value(effectiveFrom),
      notes: Value(notes),
      updatedAt: Value(updatedAt),
    );
  }

  factory ModelPricingRateRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ModelPricingRateRow(
      id: serializer.fromJson<String>(json['id']),
      providerKind: serializer.fromJson<String>(json['providerKind']),
      modelPattern: serializer.fromJson<String>(json['modelPattern']),
      inputPer1MTokensUsd: serializer.fromJson<double>(
        json['inputPer1MTokensUsd'],
      ),
      outputPer1MTokensUsd: serializer.fromJson<double>(
        json['outputPer1MTokensUsd'],
      ),
      cachedInputPer1MTokensUsd: serializer.fromJson<double>(
        json['cachedInputPer1MTokensUsd'],
      ),
      reasoningPer1MTokensUsd: serializer.fromJson<double>(
        json['reasoningPer1MTokensUsd'],
      ),
      imageCostUsd: serializer.fromJson<double>(json['imageCostUsd']),
      audioPerMinuteUsd: serializer.fromJson<double>(json['audioPerMinuteUsd']),
      videoPerSecondUsd: serializer.fromJson<double>(json['videoPerSecondUsd']),
      toolCallCostUsd: serializer.fromJson<double>(json['toolCallCostUsd']),
      localComputePer1MTokensUsd: serializer.fromJson<double>(
        json['localComputePer1MTokensUsd'],
      ),
      effectiveFrom: serializer.fromJson<int>(json['effectiveFrom']),
      notes: serializer.fromJson<String>(json['notes']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'providerKind': serializer.toJson<String>(providerKind),
      'modelPattern': serializer.toJson<String>(modelPattern),
      'inputPer1MTokensUsd': serializer.toJson<double>(inputPer1MTokensUsd),
      'outputPer1MTokensUsd': serializer.toJson<double>(outputPer1MTokensUsd),
      'cachedInputPer1MTokensUsd': serializer.toJson<double>(
        cachedInputPer1MTokensUsd,
      ),
      'reasoningPer1MTokensUsd': serializer.toJson<double>(
        reasoningPer1MTokensUsd,
      ),
      'imageCostUsd': serializer.toJson<double>(imageCostUsd),
      'audioPerMinuteUsd': serializer.toJson<double>(audioPerMinuteUsd),
      'videoPerSecondUsd': serializer.toJson<double>(videoPerSecondUsd),
      'toolCallCostUsd': serializer.toJson<double>(toolCallCostUsd),
      'localComputePer1MTokensUsd': serializer.toJson<double>(
        localComputePer1MTokensUsd,
      ),
      'effectiveFrom': serializer.toJson<int>(effectiveFrom),
      'notes': serializer.toJson<String>(notes),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  ModelPricingRateRow copyWith({
    String? id,
    String? providerKind,
    String? modelPattern,
    double? inputPer1MTokensUsd,
    double? outputPer1MTokensUsd,
    double? cachedInputPer1MTokensUsd,
    double? reasoningPer1MTokensUsd,
    double? imageCostUsd,
    double? audioPerMinuteUsd,
    double? videoPerSecondUsd,
    double? toolCallCostUsd,
    double? localComputePer1MTokensUsd,
    int? effectiveFrom,
    String? notes,
    int? updatedAt,
  }) => ModelPricingRateRow(
    id: id ?? this.id,
    providerKind: providerKind ?? this.providerKind,
    modelPattern: modelPattern ?? this.modelPattern,
    inputPer1MTokensUsd: inputPer1MTokensUsd ?? this.inputPer1MTokensUsd,
    outputPer1MTokensUsd: outputPer1MTokensUsd ?? this.outputPer1MTokensUsd,
    cachedInputPer1MTokensUsd:
        cachedInputPer1MTokensUsd ?? this.cachedInputPer1MTokensUsd,
    reasoningPer1MTokensUsd:
        reasoningPer1MTokensUsd ?? this.reasoningPer1MTokensUsd,
    imageCostUsd: imageCostUsd ?? this.imageCostUsd,
    audioPerMinuteUsd: audioPerMinuteUsd ?? this.audioPerMinuteUsd,
    videoPerSecondUsd: videoPerSecondUsd ?? this.videoPerSecondUsd,
    toolCallCostUsd: toolCallCostUsd ?? this.toolCallCostUsd,
    localComputePer1MTokensUsd:
        localComputePer1MTokensUsd ?? this.localComputePer1MTokensUsd,
    effectiveFrom: effectiveFrom ?? this.effectiveFrom,
    notes: notes ?? this.notes,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  ModelPricingRateRow copyWithCompanion(ModelPricingRatesCompanion data) {
    return ModelPricingRateRow(
      id: data.id.present ? data.id.value : this.id,
      providerKind: data.providerKind.present
          ? data.providerKind.value
          : this.providerKind,
      modelPattern: data.modelPattern.present
          ? data.modelPattern.value
          : this.modelPattern,
      inputPer1MTokensUsd: data.inputPer1MTokensUsd.present
          ? data.inputPer1MTokensUsd.value
          : this.inputPer1MTokensUsd,
      outputPer1MTokensUsd: data.outputPer1MTokensUsd.present
          ? data.outputPer1MTokensUsd.value
          : this.outputPer1MTokensUsd,
      cachedInputPer1MTokensUsd: data.cachedInputPer1MTokensUsd.present
          ? data.cachedInputPer1MTokensUsd.value
          : this.cachedInputPer1MTokensUsd,
      reasoningPer1MTokensUsd: data.reasoningPer1MTokensUsd.present
          ? data.reasoningPer1MTokensUsd.value
          : this.reasoningPer1MTokensUsd,
      imageCostUsd: data.imageCostUsd.present
          ? data.imageCostUsd.value
          : this.imageCostUsd,
      audioPerMinuteUsd: data.audioPerMinuteUsd.present
          ? data.audioPerMinuteUsd.value
          : this.audioPerMinuteUsd,
      videoPerSecondUsd: data.videoPerSecondUsd.present
          ? data.videoPerSecondUsd.value
          : this.videoPerSecondUsd,
      toolCallCostUsd: data.toolCallCostUsd.present
          ? data.toolCallCostUsd.value
          : this.toolCallCostUsd,
      localComputePer1MTokensUsd: data.localComputePer1MTokensUsd.present
          ? data.localComputePer1MTokensUsd.value
          : this.localComputePer1MTokensUsd,
      effectiveFrom: data.effectiveFrom.present
          ? data.effectiveFrom.value
          : this.effectiveFrom,
      notes: data.notes.present ? data.notes.value : this.notes,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ModelPricingRateRow(')
          ..write('id: $id, ')
          ..write('providerKind: $providerKind, ')
          ..write('modelPattern: $modelPattern, ')
          ..write('inputPer1MTokensUsd: $inputPer1MTokensUsd, ')
          ..write('outputPer1MTokensUsd: $outputPer1MTokensUsd, ')
          ..write('cachedInputPer1MTokensUsd: $cachedInputPer1MTokensUsd, ')
          ..write('reasoningPer1MTokensUsd: $reasoningPer1MTokensUsd, ')
          ..write('imageCostUsd: $imageCostUsd, ')
          ..write('audioPerMinuteUsd: $audioPerMinuteUsd, ')
          ..write('videoPerSecondUsd: $videoPerSecondUsd, ')
          ..write('toolCallCostUsd: $toolCallCostUsd, ')
          ..write('localComputePer1MTokensUsd: $localComputePer1MTokensUsd, ')
          ..write('effectiveFrom: $effectiveFrom, ')
          ..write('notes: $notes, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    providerKind,
    modelPattern,
    inputPer1MTokensUsd,
    outputPer1MTokensUsd,
    cachedInputPer1MTokensUsd,
    reasoningPer1MTokensUsd,
    imageCostUsd,
    audioPerMinuteUsd,
    videoPerSecondUsd,
    toolCallCostUsd,
    localComputePer1MTokensUsd,
    effectiveFrom,
    notes,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ModelPricingRateRow &&
          other.id == this.id &&
          other.providerKind == this.providerKind &&
          other.modelPattern == this.modelPattern &&
          other.inputPer1MTokensUsd == this.inputPer1MTokensUsd &&
          other.outputPer1MTokensUsd == this.outputPer1MTokensUsd &&
          other.cachedInputPer1MTokensUsd == this.cachedInputPer1MTokensUsd &&
          other.reasoningPer1MTokensUsd == this.reasoningPer1MTokensUsd &&
          other.imageCostUsd == this.imageCostUsd &&
          other.audioPerMinuteUsd == this.audioPerMinuteUsd &&
          other.videoPerSecondUsd == this.videoPerSecondUsd &&
          other.toolCallCostUsd == this.toolCallCostUsd &&
          other.localComputePer1MTokensUsd == this.localComputePer1MTokensUsd &&
          other.effectiveFrom == this.effectiveFrom &&
          other.notes == this.notes &&
          other.updatedAt == this.updatedAt);
}

class ModelPricingRatesCompanion extends UpdateCompanion<ModelPricingRateRow> {
  final Value<String> id;
  final Value<String> providerKind;
  final Value<String> modelPattern;
  final Value<double> inputPer1MTokensUsd;
  final Value<double> outputPer1MTokensUsd;
  final Value<double> cachedInputPer1MTokensUsd;
  final Value<double> reasoningPer1MTokensUsd;
  final Value<double> imageCostUsd;
  final Value<double> audioPerMinuteUsd;
  final Value<double> videoPerSecondUsd;
  final Value<double> toolCallCostUsd;
  final Value<double> localComputePer1MTokensUsd;
  final Value<int> effectiveFrom;
  final Value<String> notes;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const ModelPricingRatesCompanion({
    this.id = const Value.absent(),
    this.providerKind = const Value.absent(),
    this.modelPattern = const Value.absent(),
    this.inputPer1MTokensUsd = const Value.absent(),
    this.outputPer1MTokensUsd = const Value.absent(),
    this.cachedInputPer1MTokensUsd = const Value.absent(),
    this.reasoningPer1MTokensUsd = const Value.absent(),
    this.imageCostUsd = const Value.absent(),
    this.audioPerMinuteUsd = const Value.absent(),
    this.videoPerSecondUsd = const Value.absent(),
    this.toolCallCostUsd = const Value.absent(),
    this.localComputePer1MTokensUsd = const Value.absent(),
    this.effectiveFrom = const Value.absent(),
    this.notes = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ModelPricingRatesCompanion.insert({
    required String id,
    required String providerKind,
    required String modelPattern,
    this.inputPer1MTokensUsd = const Value.absent(),
    this.outputPer1MTokensUsd = const Value.absent(),
    this.cachedInputPer1MTokensUsd = const Value.absent(),
    this.reasoningPer1MTokensUsd = const Value.absent(),
    this.imageCostUsd = const Value.absent(),
    this.audioPerMinuteUsd = const Value.absent(),
    this.videoPerSecondUsd = const Value.absent(),
    this.toolCallCostUsd = const Value.absent(),
    this.localComputePer1MTokensUsd = const Value.absent(),
    required int effectiveFrom,
    this.notes = const Value.absent(),
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       providerKind = Value(providerKind),
       modelPattern = Value(modelPattern),
       effectiveFrom = Value(effectiveFrom),
       updatedAt = Value(updatedAt);
  static Insertable<ModelPricingRateRow> custom({
    Expression<String>? id,
    Expression<String>? providerKind,
    Expression<String>? modelPattern,
    Expression<double>? inputPer1MTokensUsd,
    Expression<double>? outputPer1MTokensUsd,
    Expression<double>? cachedInputPer1MTokensUsd,
    Expression<double>? reasoningPer1MTokensUsd,
    Expression<double>? imageCostUsd,
    Expression<double>? audioPerMinuteUsd,
    Expression<double>? videoPerSecondUsd,
    Expression<double>? toolCallCostUsd,
    Expression<double>? localComputePer1MTokensUsd,
    Expression<int>? effectiveFrom,
    Expression<String>? notes,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (providerKind != null) 'provider_kind': providerKind,
      if (modelPattern != null) 'model_pattern': modelPattern,
      if (inputPer1MTokensUsd != null)
        'input_per1_m_tokens_usd': inputPer1MTokensUsd,
      if (outputPer1MTokensUsd != null)
        'output_per1_m_tokens_usd': outputPer1MTokensUsd,
      if (cachedInputPer1MTokensUsd != null)
        'cached_input_per1_m_tokens_usd': cachedInputPer1MTokensUsd,
      if (reasoningPer1MTokensUsd != null)
        'reasoning_per1_m_tokens_usd': reasoningPer1MTokensUsd,
      if (imageCostUsd != null) 'image_cost_usd': imageCostUsd,
      if (audioPerMinuteUsd != null) 'audio_per_minute_usd': audioPerMinuteUsd,
      if (videoPerSecondUsd != null) 'video_per_second_usd': videoPerSecondUsd,
      if (toolCallCostUsd != null) 'tool_call_cost_usd': toolCallCostUsd,
      if (localComputePer1MTokensUsd != null)
        'local_compute_per1_m_tokens_usd': localComputePer1MTokensUsd,
      if (effectiveFrom != null) 'effective_from': effectiveFrom,
      if (notes != null) 'notes': notes,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ModelPricingRatesCompanion copyWith({
    Value<String>? id,
    Value<String>? providerKind,
    Value<String>? modelPattern,
    Value<double>? inputPer1MTokensUsd,
    Value<double>? outputPer1MTokensUsd,
    Value<double>? cachedInputPer1MTokensUsd,
    Value<double>? reasoningPer1MTokensUsd,
    Value<double>? imageCostUsd,
    Value<double>? audioPerMinuteUsd,
    Value<double>? videoPerSecondUsd,
    Value<double>? toolCallCostUsd,
    Value<double>? localComputePer1MTokensUsd,
    Value<int>? effectiveFrom,
    Value<String>? notes,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return ModelPricingRatesCompanion(
      id: id ?? this.id,
      providerKind: providerKind ?? this.providerKind,
      modelPattern: modelPattern ?? this.modelPattern,
      inputPer1MTokensUsd: inputPer1MTokensUsd ?? this.inputPer1MTokensUsd,
      outputPer1MTokensUsd: outputPer1MTokensUsd ?? this.outputPer1MTokensUsd,
      cachedInputPer1MTokensUsd:
          cachedInputPer1MTokensUsd ?? this.cachedInputPer1MTokensUsd,
      reasoningPer1MTokensUsd:
          reasoningPer1MTokensUsd ?? this.reasoningPer1MTokensUsd,
      imageCostUsd: imageCostUsd ?? this.imageCostUsd,
      audioPerMinuteUsd: audioPerMinuteUsd ?? this.audioPerMinuteUsd,
      videoPerSecondUsd: videoPerSecondUsd ?? this.videoPerSecondUsd,
      toolCallCostUsd: toolCallCostUsd ?? this.toolCallCostUsd,
      localComputePer1MTokensUsd:
          localComputePer1MTokensUsd ?? this.localComputePer1MTokensUsd,
      effectiveFrom: effectiveFrom ?? this.effectiveFrom,
      notes: notes ?? this.notes,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (providerKind.present) {
      map['provider_kind'] = Variable<String>(providerKind.value);
    }
    if (modelPattern.present) {
      map['model_pattern'] = Variable<String>(modelPattern.value);
    }
    if (inputPer1MTokensUsd.present) {
      map['input_per1_m_tokens_usd'] = Variable<double>(
        inputPer1MTokensUsd.value,
      );
    }
    if (outputPer1MTokensUsd.present) {
      map['output_per1_m_tokens_usd'] = Variable<double>(
        outputPer1MTokensUsd.value,
      );
    }
    if (cachedInputPer1MTokensUsd.present) {
      map['cached_input_per1_m_tokens_usd'] = Variable<double>(
        cachedInputPer1MTokensUsd.value,
      );
    }
    if (reasoningPer1MTokensUsd.present) {
      map['reasoning_per1_m_tokens_usd'] = Variable<double>(
        reasoningPer1MTokensUsd.value,
      );
    }
    if (imageCostUsd.present) {
      map['image_cost_usd'] = Variable<double>(imageCostUsd.value);
    }
    if (audioPerMinuteUsd.present) {
      map['audio_per_minute_usd'] = Variable<double>(audioPerMinuteUsd.value);
    }
    if (videoPerSecondUsd.present) {
      map['video_per_second_usd'] = Variable<double>(videoPerSecondUsd.value);
    }
    if (toolCallCostUsd.present) {
      map['tool_call_cost_usd'] = Variable<double>(toolCallCostUsd.value);
    }
    if (localComputePer1MTokensUsd.present) {
      map['local_compute_per1_m_tokens_usd'] = Variable<double>(
        localComputePer1MTokensUsd.value,
      );
    }
    if (effectiveFrom.present) {
      map['effective_from'] = Variable<int>(effectiveFrom.value);
    }
    if (notes.present) {
      map['notes'] = Variable<String>(notes.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ModelPricingRatesCompanion(')
          ..write('id: $id, ')
          ..write('providerKind: $providerKind, ')
          ..write('modelPattern: $modelPattern, ')
          ..write('inputPer1MTokensUsd: $inputPer1MTokensUsd, ')
          ..write('outputPer1MTokensUsd: $outputPer1MTokensUsd, ')
          ..write('cachedInputPer1MTokensUsd: $cachedInputPer1MTokensUsd, ')
          ..write('reasoningPer1MTokensUsd: $reasoningPer1MTokensUsd, ')
          ..write('imageCostUsd: $imageCostUsd, ')
          ..write('audioPerMinuteUsd: $audioPerMinuteUsd, ')
          ..write('videoPerSecondUsd: $videoPerSecondUsd, ')
          ..write('toolCallCostUsd: $toolCallCostUsd, ')
          ..write('localComputePer1MTokensUsd: $localComputePer1MTokensUsd, ')
          ..write('effectiveFrom: $effectiveFrom, ')
          ..write('notes: $notes, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $UsageBudgetRulesTable extends UsageBudgetRules
    with TableInfo<$UsageBudgetRulesTable, UsageBudgetRuleRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $UsageBudgetRulesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _workspaceIdMeta = const VerificationMeta(
    'workspaceId',
  );
  @override
  late final GeneratedColumn<String> workspaceId = GeneratedColumn<String>(
    'workspace_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scopeMeta = const VerificationMeta('scope');
  @override
  late final GeneratedColumn<String> scope = GeneratedColumn<String>(
    'scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _targetIdMeta = const VerificationMeta(
    'targetId',
  );
  @override
  late final GeneratedColumn<String> targetId = GeneratedColumn<String>(
    'target_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('*'),
  );
  static const VerificationMeta _targetLabelMeta = const VerificationMeta(
    'targetLabel',
  );
  @override
  late final GeneratedColumn<String> targetLabel = GeneratedColumn<String>(
    'target_label',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('All'),
  );
  static const VerificationMeta _periodMeta = const VerificationMeta('period');
  @override
  late final GeneratedColumn<String> period = GeneratedColumn<String>(
    'period',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('monthly'),
  );
  static const VerificationMeta _limitUsdMeta = const VerificationMeta(
    'limitUsd',
  );
  @override
  late final GeneratedColumn<double> limitUsd = GeneratedColumn<double>(
    'limit_usd',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _policyMeta = const VerificationMeta('policy');
  @override
  late final GeneratedColumn<String> policy = GeneratedColumn<String>(
    'policy',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('pause_and_notify'),
  );
  static const VerificationMeta _fallbackModelIdMeta = const VerificationMeta(
    'fallbackModelId',
  );
  @override
  late final GeneratedColumn<String> fallbackModelId = GeneratedColumn<String>(
    'fallback_model_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _enabledMeta = const VerificationMeta(
    'enabled',
  );
  @override
  late final GeneratedColumn<bool> enabled = GeneratedColumn<bool>(
    'enabled',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("enabled" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    workspaceId,
    scope,
    targetId,
    targetLabel,
    period,
    limitUsd,
    policy,
    fallbackModelId,
    enabled,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'usage_budget_rules';
  @override
  VerificationContext validateIntegrity(
    Insertable<UsageBudgetRuleRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('workspace_id')) {
      context.handle(
        _workspaceIdMeta,
        workspaceId.isAcceptableOrUnknown(
          data['workspace_id']!,
          _workspaceIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_workspaceIdMeta);
    }
    if (data.containsKey('scope')) {
      context.handle(
        _scopeMeta,
        scope.isAcceptableOrUnknown(data['scope']!, _scopeMeta),
      );
    } else if (isInserting) {
      context.missing(_scopeMeta);
    }
    if (data.containsKey('target_id')) {
      context.handle(
        _targetIdMeta,
        targetId.isAcceptableOrUnknown(data['target_id']!, _targetIdMeta),
      );
    }
    if (data.containsKey('target_label')) {
      context.handle(
        _targetLabelMeta,
        targetLabel.isAcceptableOrUnknown(
          data['target_label']!,
          _targetLabelMeta,
        ),
      );
    }
    if (data.containsKey('period')) {
      context.handle(
        _periodMeta,
        period.isAcceptableOrUnknown(data['period']!, _periodMeta),
      );
    }
    if (data.containsKey('limit_usd')) {
      context.handle(
        _limitUsdMeta,
        limitUsd.isAcceptableOrUnknown(data['limit_usd']!, _limitUsdMeta),
      );
    } else if (isInserting) {
      context.missing(_limitUsdMeta);
    }
    if (data.containsKey('policy')) {
      context.handle(
        _policyMeta,
        policy.isAcceptableOrUnknown(data['policy']!, _policyMeta),
      );
    }
    if (data.containsKey('fallback_model_id')) {
      context.handle(
        _fallbackModelIdMeta,
        fallbackModelId.isAcceptableOrUnknown(
          data['fallback_model_id']!,
          _fallbackModelIdMeta,
        ),
      );
    }
    if (data.containsKey('enabled')) {
      context.handle(
        _enabledMeta,
        enabled.isAcceptableOrUnknown(data['enabled']!, _enabledMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  UsageBudgetRuleRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return UsageBudgetRuleRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      workspaceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}workspace_id'],
      )!,
      scope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scope'],
      )!,
      targetId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}target_id'],
      )!,
      targetLabel: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}target_label'],
      )!,
      period: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}period'],
      )!,
      limitUsd: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}limit_usd'],
      )!,
      policy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}policy'],
      )!,
      fallbackModelId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fallback_model_id'],
      ),
      enabled: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}enabled'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $UsageBudgetRulesTable createAlias(String alias) {
    return $UsageBudgetRulesTable(attachedDatabase, alias);
  }
}

class UsageBudgetRuleRow extends DataClass
    implements Insertable<UsageBudgetRuleRow> {
  final String id;
  final String workspaceId;
  final String scope;
  final String targetId;
  final String targetLabel;
  final String period;
  final double limitUsd;
  final String policy;
  final String? fallbackModelId;
  final bool enabled;
  final int updatedAt;
  const UsageBudgetRuleRow({
    required this.id,
    required this.workspaceId,
    required this.scope,
    required this.targetId,
    required this.targetLabel,
    required this.period,
    required this.limitUsd,
    required this.policy,
    this.fallbackModelId,
    required this.enabled,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['workspace_id'] = Variable<String>(workspaceId);
    map['scope'] = Variable<String>(scope);
    map['target_id'] = Variable<String>(targetId);
    map['target_label'] = Variable<String>(targetLabel);
    map['period'] = Variable<String>(period);
    map['limit_usd'] = Variable<double>(limitUsd);
    map['policy'] = Variable<String>(policy);
    if (!nullToAbsent || fallbackModelId != null) {
      map['fallback_model_id'] = Variable<String>(fallbackModelId);
    }
    map['enabled'] = Variable<bool>(enabled);
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  UsageBudgetRulesCompanion toCompanion(bool nullToAbsent) {
    return UsageBudgetRulesCompanion(
      id: Value(id),
      workspaceId: Value(workspaceId),
      scope: Value(scope),
      targetId: Value(targetId),
      targetLabel: Value(targetLabel),
      period: Value(period),
      limitUsd: Value(limitUsd),
      policy: Value(policy),
      fallbackModelId: fallbackModelId == null && nullToAbsent
          ? const Value.absent()
          : Value(fallbackModelId),
      enabled: Value(enabled),
      updatedAt: Value(updatedAt),
    );
  }

  factory UsageBudgetRuleRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return UsageBudgetRuleRow(
      id: serializer.fromJson<String>(json['id']),
      workspaceId: serializer.fromJson<String>(json['workspaceId']),
      scope: serializer.fromJson<String>(json['scope']),
      targetId: serializer.fromJson<String>(json['targetId']),
      targetLabel: serializer.fromJson<String>(json['targetLabel']),
      period: serializer.fromJson<String>(json['period']),
      limitUsd: serializer.fromJson<double>(json['limitUsd']),
      policy: serializer.fromJson<String>(json['policy']),
      fallbackModelId: serializer.fromJson<String?>(json['fallbackModelId']),
      enabled: serializer.fromJson<bool>(json['enabled']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'workspaceId': serializer.toJson<String>(workspaceId),
      'scope': serializer.toJson<String>(scope),
      'targetId': serializer.toJson<String>(targetId),
      'targetLabel': serializer.toJson<String>(targetLabel),
      'period': serializer.toJson<String>(period),
      'limitUsd': serializer.toJson<double>(limitUsd),
      'policy': serializer.toJson<String>(policy),
      'fallbackModelId': serializer.toJson<String?>(fallbackModelId),
      'enabled': serializer.toJson<bool>(enabled),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  UsageBudgetRuleRow copyWith({
    String? id,
    String? workspaceId,
    String? scope,
    String? targetId,
    String? targetLabel,
    String? period,
    double? limitUsd,
    String? policy,
    Value<String?> fallbackModelId = const Value.absent(),
    bool? enabled,
    int? updatedAt,
  }) => UsageBudgetRuleRow(
    id: id ?? this.id,
    workspaceId: workspaceId ?? this.workspaceId,
    scope: scope ?? this.scope,
    targetId: targetId ?? this.targetId,
    targetLabel: targetLabel ?? this.targetLabel,
    period: period ?? this.period,
    limitUsd: limitUsd ?? this.limitUsd,
    policy: policy ?? this.policy,
    fallbackModelId: fallbackModelId.present
        ? fallbackModelId.value
        : this.fallbackModelId,
    enabled: enabled ?? this.enabled,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  UsageBudgetRuleRow copyWithCompanion(UsageBudgetRulesCompanion data) {
    return UsageBudgetRuleRow(
      id: data.id.present ? data.id.value : this.id,
      workspaceId: data.workspaceId.present
          ? data.workspaceId.value
          : this.workspaceId,
      scope: data.scope.present ? data.scope.value : this.scope,
      targetId: data.targetId.present ? data.targetId.value : this.targetId,
      targetLabel: data.targetLabel.present
          ? data.targetLabel.value
          : this.targetLabel,
      period: data.period.present ? data.period.value : this.period,
      limitUsd: data.limitUsd.present ? data.limitUsd.value : this.limitUsd,
      policy: data.policy.present ? data.policy.value : this.policy,
      fallbackModelId: data.fallbackModelId.present
          ? data.fallbackModelId.value
          : this.fallbackModelId,
      enabled: data.enabled.present ? data.enabled.value : this.enabled,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('UsageBudgetRuleRow(')
          ..write('id: $id, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('scope: $scope, ')
          ..write('targetId: $targetId, ')
          ..write('targetLabel: $targetLabel, ')
          ..write('period: $period, ')
          ..write('limitUsd: $limitUsd, ')
          ..write('policy: $policy, ')
          ..write('fallbackModelId: $fallbackModelId, ')
          ..write('enabled: $enabled, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    workspaceId,
    scope,
    targetId,
    targetLabel,
    period,
    limitUsd,
    policy,
    fallbackModelId,
    enabled,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is UsageBudgetRuleRow &&
          other.id == this.id &&
          other.workspaceId == this.workspaceId &&
          other.scope == this.scope &&
          other.targetId == this.targetId &&
          other.targetLabel == this.targetLabel &&
          other.period == this.period &&
          other.limitUsd == this.limitUsd &&
          other.policy == this.policy &&
          other.fallbackModelId == this.fallbackModelId &&
          other.enabled == this.enabled &&
          other.updatedAt == this.updatedAt);
}

class UsageBudgetRulesCompanion extends UpdateCompanion<UsageBudgetRuleRow> {
  final Value<String> id;
  final Value<String> workspaceId;
  final Value<String> scope;
  final Value<String> targetId;
  final Value<String> targetLabel;
  final Value<String> period;
  final Value<double> limitUsd;
  final Value<String> policy;
  final Value<String?> fallbackModelId;
  final Value<bool> enabled;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const UsageBudgetRulesCompanion({
    this.id = const Value.absent(),
    this.workspaceId = const Value.absent(),
    this.scope = const Value.absent(),
    this.targetId = const Value.absent(),
    this.targetLabel = const Value.absent(),
    this.period = const Value.absent(),
    this.limitUsd = const Value.absent(),
    this.policy = const Value.absent(),
    this.fallbackModelId = const Value.absent(),
    this.enabled = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  UsageBudgetRulesCompanion.insert({
    required String id,
    required String workspaceId,
    required String scope,
    this.targetId = const Value.absent(),
    this.targetLabel = const Value.absent(),
    this.period = const Value.absent(),
    required double limitUsd,
    this.policy = const Value.absent(),
    this.fallbackModelId = const Value.absent(),
    this.enabled = const Value.absent(),
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       workspaceId = Value(workspaceId),
       scope = Value(scope),
       limitUsd = Value(limitUsd),
       updatedAt = Value(updatedAt);
  static Insertable<UsageBudgetRuleRow> custom({
    Expression<String>? id,
    Expression<String>? workspaceId,
    Expression<String>? scope,
    Expression<String>? targetId,
    Expression<String>? targetLabel,
    Expression<String>? period,
    Expression<double>? limitUsd,
    Expression<String>? policy,
    Expression<String>? fallbackModelId,
    Expression<bool>? enabled,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (workspaceId != null) 'workspace_id': workspaceId,
      if (scope != null) 'scope': scope,
      if (targetId != null) 'target_id': targetId,
      if (targetLabel != null) 'target_label': targetLabel,
      if (period != null) 'period': period,
      if (limitUsd != null) 'limit_usd': limitUsd,
      if (policy != null) 'policy': policy,
      if (fallbackModelId != null) 'fallback_model_id': fallbackModelId,
      if (enabled != null) 'enabled': enabled,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  UsageBudgetRulesCompanion copyWith({
    Value<String>? id,
    Value<String>? workspaceId,
    Value<String>? scope,
    Value<String>? targetId,
    Value<String>? targetLabel,
    Value<String>? period,
    Value<double>? limitUsd,
    Value<String>? policy,
    Value<String?>? fallbackModelId,
    Value<bool>? enabled,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return UsageBudgetRulesCompanion(
      id: id ?? this.id,
      workspaceId: workspaceId ?? this.workspaceId,
      scope: scope ?? this.scope,
      targetId: targetId ?? this.targetId,
      targetLabel: targetLabel ?? this.targetLabel,
      period: period ?? this.period,
      limitUsd: limitUsd ?? this.limitUsd,
      policy: policy ?? this.policy,
      fallbackModelId: fallbackModelId ?? this.fallbackModelId,
      enabled: enabled ?? this.enabled,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (workspaceId.present) {
      map['workspace_id'] = Variable<String>(workspaceId.value);
    }
    if (scope.present) {
      map['scope'] = Variable<String>(scope.value);
    }
    if (targetId.present) {
      map['target_id'] = Variable<String>(targetId.value);
    }
    if (targetLabel.present) {
      map['target_label'] = Variable<String>(targetLabel.value);
    }
    if (period.present) {
      map['period'] = Variable<String>(period.value);
    }
    if (limitUsd.present) {
      map['limit_usd'] = Variable<double>(limitUsd.value);
    }
    if (policy.present) {
      map['policy'] = Variable<String>(policy.value);
    }
    if (fallbackModelId.present) {
      map['fallback_model_id'] = Variable<String>(fallbackModelId.value);
    }
    if (enabled.present) {
      map['enabled'] = Variable<bool>(enabled.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('UsageBudgetRulesCompanion(')
          ..write('id: $id, ')
          ..write('workspaceId: $workspaceId, ')
          ..write('scope: $scope, ')
          ..write('targetId: $targetId, ')
          ..write('targetLabel: $targetLabel, ')
          ..write('period: $period, ')
          ..write('limitUsd: $limitUsd, ')
          ..write('policy: $policy, ')
          ..write('fallbackModelId: $fallbackModelId, ')
          ..write('enabled: $enabled, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $WorkspacesTable workspaces = $WorkspacesTable(this);
  late final $RegistryMetaTable registryMeta = $RegistryMetaTable(this);
  late final $AgentsTable agents = $AgentsTable(this);
  late final $AgentRelationshipsTable agentRelationships =
      $AgentRelationshipsTable(this);
  late final $AgentSoulsTable agentSouls = $AgentSoulsTable(this);
  late final $AgentBrainsTable agentBrains = $AgentBrainsTable(this);
  late final $AgentPermissionsTableTable agentPermissionsTable =
      $AgentPermissionsTableTable(this);
  late final $AgentMemoriesTable agentMemories = $AgentMemoriesTable(this);
  late final $AgentConversationsTable agentConversations =
      $AgentConversationsTable(this);
  late final $AgentMessagesTable agentMessages = $AgentMessagesTable(this);
  late final $AgentSkillsTable agentSkills = $AgentSkillsTable(this);
  late final $AgentToolsTable agentTools = $AgentToolsTable(this);
  late final $AgentMcpServersTable agentMcpServers = $AgentMcpServersTable(
    this,
  );
  late final $AgentKnowledgeFilesTable agentKnowledgeFiles =
      $AgentKnowledgeFilesTable(this);
  late final $AgentExecutionLogsTable agentExecutionLogs =
      $AgentExecutionLogsTable(this);
  late final $StudioPrefsTable studioPrefs = $StudioPrefsTable(this);
  late final $ProviderConnectionsTable providerConnections =
      $ProviderConnectionsTable(this);
  late final $WorkspaceModelsTable workspaceModels = $WorkspaceModelsTable(
    this,
  );
  late final $ModelPlaygroundConversationsTable modelPlaygroundConversations =
      $ModelPlaygroundConversationsTable(this);
  late final $ModelPlaygroundMessagesTable modelPlaygroundMessages =
      $ModelPlaygroundMessagesTable(this);
  late final $SpeechProviderConnectionsTable speechProviderConnections =
      $SpeechProviderConnectionsTable(this);
  late final $WorkspaceSpeechSettingsTableTable workspaceSpeechSettingsTable =
      $WorkspaceSpeechSettingsTableTable(this);
  late final $GeneratedMediaItemsTable generatedMediaItems =
      $GeneratedMediaItemsTable(this);
  late final $AiUsageRecordsTable aiUsageRecords = $AiUsageRecordsTable(this);
  late final $ModelPricingRatesTable modelPricingRates =
      $ModelPricingRatesTable(this);
  late final $UsageBudgetRulesTable usageBudgetRules = $UsageBudgetRulesTable(
    this,
  );
  late final Index idxWorkspacesRecency = Index(
    'idx_workspaces_recency',
    'CREATE INDEX idx_workspaces_recency ON workspaces (last_used_at, id)',
  );
  late final Index idxAgentsWorkspace = Index(
    'idx_agents_workspace',
    'CREATE INDEX idx_agents_workspace ON agents (workspace_id, parent_id)',
  );
  late final Index idxRelWorkspace = Index(
    'idx_rel_workspace',
    'CREATE INDEX idx_rel_workspace ON agent_relationships (workspace_id)',
  );
  late final Index idxMemoryAgent = Index(
    'idx_memory_agent',
    'CREATE INDEX idx_memory_agent ON agent_memories (agent_id)',
  );
  late final Index idxConvAgent = Index(
    'idx_conv_agent',
    'CREATE INDEX idx_conv_agent ON agent_conversations (agent_id)',
  );
  late final Index idxMsgConv = Index(
    'idx_msg_conv',
    'CREATE INDEX idx_msg_conv ON agent_messages (conversation_id)',
  );
  late final Index idxSkillAgent = Index(
    'idx_skill_agent',
    'CREATE INDEX idx_skill_agent ON agent_skills (agent_id)',
  );
  late final Index idxToolAgent = Index(
    'idx_tool_agent',
    'CREATE INDEX idx_tool_agent ON agent_tools (agent_id)',
  );
  late final Index idxMcpAgent = Index(
    'idx_mcp_agent',
    'CREATE INDEX idx_mcp_agent ON agent_mcp_servers (agent_id)',
  );
  late final Index idxFileAgent = Index(
    'idx_file_agent',
    'CREATE INDEX idx_file_agent ON agent_knowledge_files (agent_id)',
  );
  late final Index idxExecLogAgent = Index(
    'idx_exec_log_agent',
    'CREATE INDEX idx_exec_log_agent ON agent_execution_logs (agent_id, started_at)',
  );
  late final Index idxProviderWs = Index(
    'idx_provider_ws',
    'CREATE INDEX idx_provider_ws ON provider_connections (workspace_id)',
  );
  late final Index idxModelWs = Index(
    'idx_model_ws',
    'CREATE INDEX idx_model_ws ON workspace_models (workspace_id)',
  );
  late final Index idxPgConvWs = Index(
    'idx_pg_conv_ws',
    'CREATE INDEX idx_pg_conv_ws ON model_playground_conversations (workspace_id)',
  );
  late final Index idxPgMsgConv = Index(
    'idx_pg_msg_conv',
    'CREATE INDEX idx_pg_msg_conv ON model_playground_messages (conversation_id)',
  );
  late final Index idxSpeechConnWs = Index(
    'idx_speech_conn_ws',
    'CREATE INDEX idx_speech_conn_ws ON speech_provider_connections (workspace_id)',
  );
  late final Index idxMediaWs = Index(
    'idx_media_ws',
    'CREATE INDEX idx_media_ws ON generated_media_items (workspace_id, created_at)',
  );
  late final Index idxUsageWsTime = Index(
    'idx_usage_ws_time',
    'CREATE INDEX idx_usage_ws_time ON ai_usage_records (workspace_id, created_at)',
  );
  late final Index idxUsageTask = Index(
    'idx_usage_task',
    'CREATE INDEX idx_usage_task ON ai_usage_records (task_id, created_at)',
  );
  late final Index idxUsageMessage = Index(
    'idx_usage_message',
    'CREATE INDEX idx_usage_message ON ai_usage_records (message_id)',
  );
  late final Index idxUsageModel = Index(
    'idx_usage_model',
    'CREATE INDEX idx_usage_model ON ai_usage_records (model_id, created_at)',
  );
  late final Index idxPricingProvider = Index(
    'idx_pricing_provider',
    'CREATE INDEX idx_pricing_provider ON model_pricing_rates (provider_kind, effective_from)',
  );
  late final Index idxBudgetWsScope = Index(
    'idx_budget_ws_scope',
    'CREATE INDEX idx_budget_ws_scope ON usage_budget_rules (workspace_id, scope)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    workspaces,
    registryMeta,
    agents,
    agentRelationships,
    agentSouls,
    agentBrains,
    agentPermissionsTable,
    agentMemories,
    agentConversations,
    agentMessages,
    agentSkills,
    agentTools,
    agentMcpServers,
    agentKnowledgeFiles,
    agentExecutionLogs,
    studioPrefs,
    providerConnections,
    workspaceModels,
    modelPlaygroundConversations,
    modelPlaygroundMessages,
    speechProviderConnections,
    workspaceSpeechSettingsTable,
    generatedMediaItems,
    aiUsageRecords,
    modelPricingRates,
    usageBudgetRules,
    idxWorkspacesRecency,
    idxAgentsWorkspace,
    idxRelWorkspace,
    idxMemoryAgent,
    idxConvAgent,
    idxMsgConv,
    idxSkillAgent,
    idxToolAgent,
    idxMcpAgent,
    idxFileAgent,
    idxExecLogAgent,
    idxProviderWs,
    idxModelWs,
    idxPgConvWs,
    idxPgMsgConv,
    idxSpeechConnWs,
    idxMediaWs,
    idxUsageWsTime,
    idxUsageTask,
    idxUsageMessage,
    idxUsageModel,
    idxPricingProvider,
    idxBudgetWsScope,
  ];
}

typedef $$WorkspacesTableCreateCompanionBuilder = WorkspacesCompanion Function({
  required String id,
  required String name,
  Value<String?> description,
  required String deployment,
  required String location,
  required String status,
  required int createdAt,
  required int lastUsedAt,
  Value<bool> isDemo,
  Value<int> rowid,
});
typedef $$WorkspacesTableUpdateCompanionBuilder = WorkspacesCompanion Function({
  Value<String> id,
  Value<String> name,
  Value<String?> description,
  Value<String> deployment,
  Value<String> location,
  Value<String> status,
  Value<int> createdAt,
  Value<int> lastUsedAt,
  Value<bool> isDemo,
  Value<int> rowid,
});

class $$WorkspacesTableFilterComposer
    extends Composer<_$AppDatabase, $WorkspacesTable> {
  $$WorkspacesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get deployment => $composableBuilder(
    column: $table.deployment,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get location => $composableBuilder(
    column: $table.location,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastUsedAt => $composableBuilder(
    column: $table.lastUsedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isDemo => $composableBuilder(
    column: $table.isDemo,
    builder: (column) => ColumnFilters(column),
  );
}

class $$WorkspacesTableOrderingComposer
    extends Composer<_$AppDatabase, $WorkspacesTable> {
  $$WorkspacesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get deployment => $composableBuilder(
    column: $table.deployment,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get location => $composableBuilder(
    column: $table.location,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastUsedAt => $composableBuilder(
    column: $table.lastUsedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isDemo => $composableBuilder(
    column: $table.isDemo,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$WorkspacesTableAnnotationComposer
    extends Composer<_$AppDatabase, $WorkspacesTable> {
  $$WorkspacesTableAnnotationComposer({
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

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<String> get deployment => $composableBuilder(
    column: $table.deployment,
    builder: (column) => column,
  );

  GeneratedColumn<String> get location =>
      $composableBuilder(column: $table.location, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get lastUsedAt => $composableBuilder(
    column: $table.lastUsedAt,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isDemo =>
      $composableBuilder(column: $table.isDemo, builder: (column) => column);
}

class $$WorkspacesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $WorkspacesTable,
          WorkspaceRow,
          $$WorkspacesTableFilterComposer,
          $$WorkspacesTableOrderingComposer,
          $$WorkspacesTableAnnotationComposer,
          $$WorkspacesTableCreateCompanionBuilder,
          $$WorkspacesTableUpdateCompanionBuilder,
          (
            WorkspaceRow,
            BaseReferences<_$AppDatabase, $WorkspacesTable, WorkspaceRow>,
          ),
          WorkspaceRow,
          PrefetchHooks Function()
        > {
  $$WorkspacesTableTableManager(_$AppDatabase db, $WorkspacesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$WorkspacesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$WorkspacesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$WorkspacesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> description = const Value.absent(),
                Value<String> deployment = const Value.absent(),
                Value<String> location = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> lastUsedAt = const Value.absent(),
                Value<bool> isDemo = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WorkspacesCompanion(
                id: id,
                name: name,
                description: description,
                deployment: deployment,
                location: location,
                status: status,
                createdAt: createdAt,
                lastUsedAt: lastUsedAt,
                isDemo: isDemo,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                Value<String?> description = const Value.absent(),
                required String deployment,
                required String location,
                required String status,
                required int createdAt,
                required int lastUsedAt,
                Value<bool> isDemo = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WorkspacesCompanion.insert(
                id: id,
                name: name,
                description: description,
                deployment: deployment,
                location: location,
                status: status,
                createdAt: createdAt,
                lastUsedAt: lastUsedAt,
                isDemo: isDemo,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$WorkspacesTable, WorkspaceRow>(table),
                  BaseReferences<_$AppDatabase, $WorkspacesTable, WorkspaceRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$WorkspacesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $WorkspacesTable,
      WorkspaceRow,
      $$WorkspacesTableFilterComposer,
      $$WorkspacesTableOrderingComposer,
      $$WorkspacesTableAnnotationComposer,
      $$WorkspacesTableCreateCompanionBuilder,
      $$WorkspacesTableUpdateCompanionBuilder,
      (
        WorkspaceRow,
        BaseReferences<_$AppDatabase, $WorkspacesTable, WorkspaceRow>,
      ),
      WorkspaceRow,
      PrefetchHooks Function()
    >;
typedef $$RegistryMetaTableCreateCompanionBuilder =
    RegistryMetaCompanion Function({
      required String key,
      required String value,
      Value<int> rowid,
    });
typedef $$RegistryMetaTableUpdateCompanionBuilder =
    RegistryMetaCompanion Function({
      Value<String> key,
      Value<String> value,
      Value<int> rowid,
    });

class $$RegistryMetaTableFilterComposer
    extends Composer<_$AppDatabase, $RegistryMetaTable> {
  $$RegistryMetaTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$RegistryMetaTableOrderingComposer
    extends Composer<_$AppDatabase, $RegistryMetaTable> {
  $$RegistryMetaTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$RegistryMetaTableAnnotationComposer
    extends Composer<_$AppDatabase, $RegistryMetaTable> {
  $$RegistryMetaTableAnnotationComposer({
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

class $$RegistryMetaTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $RegistryMetaTable,
          RegistryMetaRow,
          $$RegistryMetaTableFilterComposer,
          $$RegistryMetaTableOrderingComposer,
          $$RegistryMetaTableAnnotationComposer,
          $$RegistryMetaTableCreateCompanionBuilder,
          $$RegistryMetaTableUpdateCompanionBuilder,
          (
            RegistryMetaRow,
            BaseReferences<_$AppDatabase, $RegistryMetaTable, RegistryMetaRow>,
          ),
          RegistryMetaRow,
          PrefetchHooks Function()
        > {
  $$RegistryMetaTableTableManager(_$AppDatabase db, $RegistryMetaTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$RegistryMetaTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$RegistryMetaTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$RegistryMetaTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => RegistryMetaCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback:
              ({
                required String key,
                required String value,
                Value<int> rowid = const Value.absent(),
              }) => RegistryMetaCompanion.insert(
                key: key,
                value: value,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$RegistryMetaTable, RegistryMetaRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $RegistryMetaTable,
                    RegistryMetaRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$RegistryMetaTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $RegistryMetaTable,
      RegistryMetaRow,
      $$RegistryMetaTableFilterComposer,
      $$RegistryMetaTableOrderingComposer,
      $$RegistryMetaTableAnnotationComposer,
      $$RegistryMetaTableCreateCompanionBuilder,
      $$RegistryMetaTableUpdateCompanionBuilder,
      (
        RegistryMetaRow,
        BaseReferences<_$AppDatabase, $RegistryMetaTable, RegistryMetaRow>,
      ),
      RegistryMetaRow,
      PrefetchHooks Function()
    >;
typedef $$AgentsTableCreateCompanionBuilder = AgentsCompanion Function({
  required String id,
  required String workspaceId,
  Value<String?> parentId,
  required String name,
  Value<String?> description,
  required String iconKey,
  required String agentType,
  required String status,
  Value<double?> posX,
  Value<double?> posY,
  Value<bool> isSample,
  required int createdAt,
  required int updatedAt,
  Value<int> rowid,
});
typedef $$AgentsTableUpdateCompanionBuilder = AgentsCompanion Function({
  Value<String> id,
  Value<String> workspaceId,
  Value<String?> parentId,
  Value<String> name,
  Value<String?> description,
  Value<String> iconKey,
  Value<String> agentType,
  Value<String> status,
  Value<double?> posX,
  Value<double?> posY,
  Value<bool> isSample,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int> rowid,
});

class $$AgentsTableFilterComposer
    extends Composer<_$AppDatabase, $AgentsTable> {
  $$AgentsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get parentId => $composableBuilder(
    column: $table.parentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get agentType => $composableBuilder(
    column: $table.agentType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get posX => $composableBuilder(
    column: $table.posX,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get posY => $composableBuilder(
    column: $table.posY,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isSample => $composableBuilder(
    column: $table.isSample,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AgentsTableOrderingComposer
    extends Composer<_$AppDatabase, $AgentsTable> {
  $$AgentsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get parentId => $composableBuilder(
    column: $table.parentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get agentType => $composableBuilder(
    column: $table.agentType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get posX => $composableBuilder(
    column: $table.posX,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get posY => $composableBuilder(
    column: $table.posY,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isSample => $composableBuilder(
    column: $table.isSample,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AgentsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AgentsTable> {
  $$AgentsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get parentId =>
      $composableBuilder(column: $table.parentId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<String> get iconKey =>
      $composableBuilder(column: $table.iconKey, builder: (column) => column);

  GeneratedColumn<String> get agentType =>
      $composableBuilder(column: $table.agentType, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<double> get posX =>
      $composableBuilder(column: $table.posX, builder: (column) => column);

  GeneratedColumn<double> get posY =>
      $composableBuilder(column: $table.posY, builder: (column) => column);

  GeneratedColumn<bool> get isSample =>
      $composableBuilder(column: $table.isSample, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$AgentsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AgentsTable,
          AgentRow,
          $$AgentsTableFilterComposer,
          $$AgentsTableOrderingComposer,
          $$AgentsTableAnnotationComposer,
          $$AgentsTableCreateCompanionBuilder,
          $$AgentsTableUpdateCompanionBuilder,
          (AgentRow, BaseReferences<_$AppDatabase, $AgentsTable, AgentRow>),
          AgentRow,
          PrefetchHooks Function()
        > {
  $$AgentsTableTableManager(_$AppDatabase db, $AgentsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AgentsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AgentsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AgentsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> workspaceId = const Value.absent(),
                Value<String?> parentId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> description = const Value.absent(),
                Value<String> iconKey = const Value.absent(),
                Value<String> agentType = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<double?> posX = const Value.absent(),
                Value<double?> posY = const Value.absent(),
                Value<bool> isSample = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentsCompanion(
                id: id,
                workspaceId: workspaceId,
                parentId: parentId,
                name: name,
                description: description,
                iconKey: iconKey,
                agentType: agentType,
                status: status,
                posX: posX,
                posY: posY,
                isSample: isSample,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String workspaceId,
                Value<String?> parentId = const Value.absent(),
                required String name,
                Value<String?> description = const Value.absent(),
                required String iconKey,
                required String agentType,
                required String status,
                Value<double?> posX = const Value.absent(),
                Value<double?> posY = const Value.absent(),
                Value<bool> isSample = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => AgentsCompanion.insert(
                id: id,
                workspaceId: workspaceId,
                parentId: parentId,
                name: name,
                description: description,
                iconKey: iconKey,
                agentType: agentType,
                status: status,
                posX: posX,
                posY: posY,
                isSample: isSample,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AgentsTable, AgentRow>(table),
                  BaseReferences<_$AppDatabase, $AgentsTable, AgentRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AgentsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AgentsTable,
      AgentRow,
      $$AgentsTableFilterComposer,
      $$AgentsTableOrderingComposer,
      $$AgentsTableAnnotationComposer,
      $$AgentsTableCreateCompanionBuilder,
      $$AgentsTableUpdateCompanionBuilder,
      (AgentRow, BaseReferences<_$AppDatabase, $AgentsTable, AgentRow>),
      AgentRow,
      PrefetchHooks Function()
    >;
typedef $$AgentRelationshipsTableCreateCompanionBuilder =
    AgentRelationshipsCompanion Function({
      required String id,
      required String workspaceId,
      required String sourceAgentId,
      required String targetAgentId,
      required String relType,
      Value<String?> label,
      Value<bool> isSample,
      Value<int> rowid,
    });
typedef $$AgentRelationshipsTableUpdateCompanionBuilder =
    AgentRelationshipsCompanion Function({
      Value<String> id,
      Value<String> workspaceId,
      Value<String> sourceAgentId,
      Value<String> targetAgentId,
      Value<String> relType,
      Value<String?> label,
      Value<bool> isSample,
      Value<int> rowid,
    });

class $$AgentRelationshipsTableFilterComposer
    extends Composer<_$AppDatabase, $AgentRelationshipsTable> {
  $$AgentRelationshipsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceAgentId => $composableBuilder(
    column: $table.sourceAgentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get targetAgentId => $composableBuilder(
    column: $table.targetAgentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get relType => $composableBuilder(
    column: $table.relType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get label => $composableBuilder(
    column: $table.label,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isSample => $composableBuilder(
    column: $table.isSample,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AgentRelationshipsTableOrderingComposer
    extends Composer<_$AppDatabase, $AgentRelationshipsTable> {
  $$AgentRelationshipsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceAgentId => $composableBuilder(
    column: $table.sourceAgentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get targetAgentId => $composableBuilder(
    column: $table.targetAgentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get relType => $composableBuilder(
    column: $table.relType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get label => $composableBuilder(
    column: $table.label,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isSample => $composableBuilder(
    column: $table.isSample,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AgentRelationshipsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AgentRelationshipsTable> {
  $$AgentRelationshipsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sourceAgentId => $composableBuilder(
    column: $table.sourceAgentId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get targetAgentId => $composableBuilder(
    column: $table.targetAgentId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get relType =>
      $composableBuilder(column: $table.relType, builder: (column) => column);

  GeneratedColumn<String> get label =>
      $composableBuilder(column: $table.label, builder: (column) => column);

  GeneratedColumn<bool> get isSample =>
      $composableBuilder(column: $table.isSample, builder: (column) => column);
}

class $$AgentRelationshipsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AgentRelationshipsTable,
          AgentRelationshipRow,
          $$AgentRelationshipsTableFilterComposer,
          $$AgentRelationshipsTableOrderingComposer,
          $$AgentRelationshipsTableAnnotationComposer,
          $$AgentRelationshipsTableCreateCompanionBuilder,
          $$AgentRelationshipsTableUpdateCompanionBuilder,
          (
            AgentRelationshipRow,
            BaseReferences<
              _$AppDatabase,
              $AgentRelationshipsTable,
              AgentRelationshipRow
            >,
          ),
          AgentRelationshipRow,
          PrefetchHooks Function()
        > {
  $$AgentRelationshipsTableTableManager(
    _$AppDatabase db,
    $AgentRelationshipsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AgentRelationshipsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AgentRelationshipsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AgentRelationshipsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> workspaceId = const Value.absent(),
                Value<String> sourceAgentId = const Value.absent(),
                Value<String> targetAgentId = const Value.absent(),
                Value<String> relType = const Value.absent(),
                Value<String?> label = const Value.absent(),
                Value<bool> isSample = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentRelationshipsCompanion(
                id: id,
                workspaceId: workspaceId,
                sourceAgentId: sourceAgentId,
                targetAgentId: targetAgentId,
                relType: relType,
                label: label,
                isSample: isSample,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String workspaceId,
                required String sourceAgentId,
                required String targetAgentId,
                required String relType,
                Value<String?> label = const Value.absent(),
                Value<bool> isSample = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentRelationshipsCompanion.insert(
                id: id,
                workspaceId: workspaceId,
                sourceAgentId: sourceAgentId,
                targetAgentId: targetAgentId,
                relType: relType,
                label: label,
                isSample: isSample,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AgentRelationshipsTable, AgentRelationshipRow>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $AgentRelationshipsTable,
                    AgentRelationshipRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AgentRelationshipsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AgentRelationshipsTable,
      AgentRelationshipRow,
      $$AgentRelationshipsTableFilterComposer,
      $$AgentRelationshipsTableOrderingComposer,
      $$AgentRelationshipsTableAnnotationComposer,
      $$AgentRelationshipsTableCreateCompanionBuilder,
      $$AgentRelationshipsTableUpdateCompanionBuilder,
      (
        AgentRelationshipRow,
        BaseReferences<
          _$AppDatabase,
          $AgentRelationshipsTable,
          AgentRelationshipRow
        >,
      ),
      AgentRelationshipRow,
      PrefetchHooks Function()
    >;
typedef $$AgentSoulsTableCreateCompanionBuilder = AgentSoulsCompanion Function({
  required String agentId,
  Value<String> purpose,
  Value<String> personality,
  Value<String> systemInstructions,
  Value<String> behavioralPrinciples,
  Value<String> constraints,
  Value<String> identityNotes,
  Value<int> rowid,
});
typedef $$AgentSoulsTableUpdateCompanionBuilder = AgentSoulsCompanion Function({
  Value<String> agentId,
  Value<String> purpose,
  Value<String> personality,
  Value<String> systemInstructions,
  Value<String> behavioralPrinciples,
  Value<String> constraints,
  Value<String> identityNotes,
  Value<int> rowid,
});

class $$AgentSoulsTableFilterComposer
    extends Composer<_$AppDatabase, $AgentSoulsTable> {
  $$AgentSoulsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get purpose => $composableBuilder(
    column: $table.purpose,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get personality => $composableBuilder(
    column: $table.personality,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get systemInstructions => $composableBuilder(
    column: $table.systemInstructions,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get behavioralPrinciples => $composableBuilder(
    column: $table.behavioralPrinciples,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get constraints => $composableBuilder(
    column: $table.constraints,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get identityNotes => $composableBuilder(
    column: $table.identityNotes,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AgentSoulsTableOrderingComposer
    extends Composer<_$AppDatabase, $AgentSoulsTable> {
  $$AgentSoulsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get purpose => $composableBuilder(
    column: $table.purpose,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get personality => $composableBuilder(
    column: $table.personality,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get systemInstructions => $composableBuilder(
    column: $table.systemInstructions,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get behavioralPrinciples => $composableBuilder(
    column: $table.behavioralPrinciples,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get constraints => $composableBuilder(
    column: $table.constraints,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get identityNotes => $composableBuilder(
    column: $table.identityNotes,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AgentSoulsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AgentSoulsTable> {
  $$AgentSoulsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get agentId =>
      $composableBuilder(column: $table.agentId, builder: (column) => column);

  GeneratedColumn<String> get purpose =>
      $composableBuilder(column: $table.purpose, builder: (column) => column);

  GeneratedColumn<String> get personality => $composableBuilder(
    column: $table.personality,
    builder: (column) => column,
  );

  GeneratedColumn<String> get systemInstructions => $composableBuilder(
    column: $table.systemInstructions,
    builder: (column) => column,
  );

  GeneratedColumn<String> get behavioralPrinciples => $composableBuilder(
    column: $table.behavioralPrinciples,
    builder: (column) => column,
  );

  GeneratedColumn<String> get constraints => $composableBuilder(
    column: $table.constraints,
    builder: (column) => column,
  );

  GeneratedColumn<String> get identityNotes => $composableBuilder(
    column: $table.identityNotes,
    builder: (column) => column,
  );
}

class $$AgentSoulsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AgentSoulsTable,
          AgentSoulRow,
          $$AgentSoulsTableFilterComposer,
          $$AgentSoulsTableOrderingComposer,
          $$AgentSoulsTableAnnotationComposer,
          $$AgentSoulsTableCreateCompanionBuilder,
          $$AgentSoulsTableUpdateCompanionBuilder,
          (
            AgentSoulRow,
            BaseReferences<_$AppDatabase, $AgentSoulsTable, AgentSoulRow>,
          ),
          AgentSoulRow,
          PrefetchHooks Function()
        > {
  $$AgentSoulsTableTableManager(_$AppDatabase db, $AgentSoulsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AgentSoulsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AgentSoulsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AgentSoulsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> agentId = const Value.absent(),
                Value<String> purpose = const Value.absent(),
                Value<String> personality = const Value.absent(),
                Value<String> systemInstructions = const Value.absent(),
                Value<String> behavioralPrinciples = const Value.absent(),
                Value<String> constraints = const Value.absent(),
                Value<String> identityNotes = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentSoulsCompanion(
                agentId: agentId,
                purpose: purpose,
                personality: personality,
                systemInstructions: systemInstructions,
                behavioralPrinciples: behavioralPrinciples,
                constraints: constraints,
                identityNotes: identityNotes,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String agentId,
                Value<String> purpose = const Value.absent(),
                Value<String> personality = const Value.absent(),
                Value<String> systemInstructions = const Value.absent(),
                Value<String> behavioralPrinciples = const Value.absent(),
                Value<String> constraints = const Value.absent(),
                Value<String> identityNotes = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentSoulsCompanion.insert(
                agentId: agentId,
                purpose: purpose,
                personality: personality,
                systemInstructions: systemInstructions,
                behavioralPrinciples: behavioralPrinciples,
                constraints: constraints,
                identityNotes: identityNotes,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AgentSoulsTable, AgentSoulRow>(table),
                  BaseReferences<_$AppDatabase, $AgentSoulsTable, AgentSoulRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AgentSoulsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AgentSoulsTable,
      AgentSoulRow,
      $$AgentSoulsTableFilterComposer,
      $$AgentSoulsTableOrderingComposer,
      $$AgentSoulsTableAnnotationComposer,
      $$AgentSoulsTableCreateCompanionBuilder,
      $$AgentSoulsTableUpdateCompanionBuilder,
      (
        AgentSoulRow,
        BaseReferences<_$AppDatabase, $AgentSoulsTable, AgentSoulRow>,
      ),
      AgentSoulRow,
      PrefetchHooks Function()
    >;
typedef $$AgentBrainsTableCreateCompanionBuilder =
    AgentBrainsCompanion Function({
      required String agentId,
      Value<String> provider,
      Value<String> modelName,
      Value<String> fallbackModel,
      Value<String?> primaryModelId,
      Value<String?> fallbackModelId,
      Value<String> reasoningMode,
      Value<String> planningBehavior,
      Value<String> taskDecomposition,
      Value<String> contextManagement,
      Value<String> decisionStrategy,
      Value<String> responseStyle,
      Value<String> errorHandling,
      Value<String> delegationStrategy,
      Value<double> temperature,
      Value<double> topP,
      Value<int> maxTokens,
      Value<bool> toolCallingEnabled,
      Value<String> memoryRetrievalMode,
      Value<String> memoryRetentionPolicy,
      Value<String> scheduleMode,
      Value<String> scheduleExpression,
      Value<bool> isLocalModel,
      Value<String> apiCredentialRef,
      Value<int> rowid,
    });
typedef $$AgentBrainsTableUpdateCompanionBuilder =
    AgentBrainsCompanion Function({
      Value<String> agentId,
      Value<String> provider,
      Value<String> modelName,
      Value<String> fallbackModel,
      Value<String?> primaryModelId,
      Value<String?> fallbackModelId,
      Value<String> reasoningMode,
      Value<String> planningBehavior,
      Value<String> taskDecomposition,
      Value<String> contextManagement,
      Value<String> decisionStrategy,
      Value<String> responseStyle,
      Value<String> errorHandling,
      Value<String> delegationStrategy,
      Value<double> temperature,
      Value<double> topP,
      Value<int> maxTokens,
      Value<bool> toolCallingEnabled,
      Value<String> memoryRetrievalMode,
      Value<String> memoryRetentionPolicy,
      Value<String> scheduleMode,
      Value<String> scheduleExpression,
      Value<bool> isLocalModel,
      Value<String> apiCredentialRef,
      Value<int> rowid,
    });

class $$AgentBrainsTableFilterComposer
    extends Composer<_$AppDatabase, $AgentBrainsTable> {
  $$AgentBrainsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get provider => $composableBuilder(
    column: $table.provider,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get modelName => $composableBuilder(
    column: $table.modelName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fallbackModel => $composableBuilder(
    column: $table.fallbackModel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get primaryModelId => $composableBuilder(
    column: $table.primaryModelId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fallbackModelId => $composableBuilder(
    column: $table.fallbackModelId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reasoningMode => $composableBuilder(
    column: $table.reasoningMode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get planningBehavior => $composableBuilder(
    column: $table.planningBehavior,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get taskDecomposition => $composableBuilder(
    column: $table.taskDecomposition,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get contextManagement => $composableBuilder(
    column: $table.contextManagement,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get decisionStrategy => $composableBuilder(
    column: $table.decisionStrategy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get responseStyle => $composableBuilder(
    column: $table.responseStyle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get errorHandling => $composableBuilder(
    column: $table.errorHandling,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get delegationStrategy => $composableBuilder(
    column: $table.delegationStrategy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get temperature => $composableBuilder(
    column: $table.temperature,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get topP => $composableBuilder(
    column: $table.topP,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get maxTokens => $composableBuilder(
    column: $table.maxTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get toolCallingEnabled => $composableBuilder(
    column: $table.toolCallingEnabled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get memoryRetrievalMode => $composableBuilder(
    column: $table.memoryRetrievalMode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get memoryRetentionPolicy => $composableBuilder(
    column: $table.memoryRetentionPolicy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scheduleMode => $composableBuilder(
    column: $table.scheduleMode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scheduleExpression => $composableBuilder(
    column: $table.scheduleExpression,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isLocalModel => $composableBuilder(
    column: $table.isLocalModel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get apiCredentialRef => $composableBuilder(
    column: $table.apiCredentialRef,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AgentBrainsTableOrderingComposer
    extends Composer<_$AppDatabase, $AgentBrainsTable> {
  $$AgentBrainsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get provider => $composableBuilder(
    column: $table.provider,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modelName => $composableBuilder(
    column: $table.modelName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fallbackModel => $composableBuilder(
    column: $table.fallbackModel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get primaryModelId => $composableBuilder(
    column: $table.primaryModelId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fallbackModelId => $composableBuilder(
    column: $table.fallbackModelId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reasoningMode => $composableBuilder(
    column: $table.reasoningMode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get planningBehavior => $composableBuilder(
    column: $table.planningBehavior,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get taskDecomposition => $composableBuilder(
    column: $table.taskDecomposition,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get contextManagement => $composableBuilder(
    column: $table.contextManagement,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get decisionStrategy => $composableBuilder(
    column: $table.decisionStrategy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get responseStyle => $composableBuilder(
    column: $table.responseStyle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get errorHandling => $composableBuilder(
    column: $table.errorHandling,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get delegationStrategy => $composableBuilder(
    column: $table.delegationStrategy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get temperature => $composableBuilder(
    column: $table.temperature,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get topP => $composableBuilder(
    column: $table.topP,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get maxTokens => $composableBuilder(
    column: $table.maxTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get toolCallingEnabled => $composableBuilder(
    column: $table.toolCallingEnabled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get memoryRetrievalMode => $composableBuilder(
    column: $table.memoryRetrievalMode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get memoryRetentionPolicy => $composableBuilder(
    column: $table.memoryRetentionPolicy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scheduleMode => $composableBuilder(
    column: $table.scheduleMode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scheduleExpression => $composableBuilder(
    column: $table.scheduleExpression,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isLocalModel => $composableBuilder(
    column: $table.isLocalModel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get apiCredentialRef => $composableBuilder(
    column: $table.apiCredentialRef,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AgentBrainsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AgentBrainsTable> {
  $$AgentBrainsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get agentId =>
      $composableBuilder(column: $table.agentId, builder: (column) => column);

  GeneratedColumn<String> get provider =>
      $composableBuilder(column: $table.provider, builder: (column) => column);

  GeneratedColumn<String> get modelName =>
      $composableBuilder(column: $table.modelName, builder: (column) => column);

  GeneratedColumn<String> get fallbackModel => $composableBuilder(
    column: $table.fallbackModel,
    builder: (column) => column,
  );

  GeneratedColumn<String> get primaryModelId => $composableBuilder(
    column: $table.primaryModelId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get fallbackModelId => $composableBuilder(
    column: $table.fallbackModelId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get reasoningMode => $composableBuilder(
    column: $table.reasoningMode,
    builder: (column) => column,
  );

  GeneratedColumn<String> get planningBehavior => $composableBuilder(
    column: $table.planningBehavior,
    builder: (column) => column,
  );

  GeneratedColumn<String> get taskDecomposition => $composableBuilder(
    column: $table.taskDecomposition,
    builder: (column) => column,
  );

  GeneratedColumn<String> get contextManagement => $composableBuilder(
    column: $table.contextManagement,
    builder: (column) => column,
  );

  GeneratedColumn<String> get decisionStrategy => $composableBuilder(
    column: $table.decisionStrategy,
    builder: (column) => column,
  );

  GeneratedColumn<String> get responseStyle => $composableBuilder(
    column: $table.responseStyle,
    builder: (column) => column,
  );

  GeneratedColumn<String> get errorHandling => $composableBuilder(
    column: $table.errorHandling,
    builder: (column) => column,
  );

  GeneratedColumn<String> get delegationStrategy => $composableBuilder(
    column: $table.delegationStrategy,
    builder: (column) => column,
  );

  GeneratedColumn<double> get temperature => $composableBuilder(
    column: $table.temperature,
    builder: (column) => column,
  );

  GeneratedColumn<double> get topP =>
      $composableBuilder(column: $table.topP, builder: (column) => column);

  GeneratedColumn<int> get maxTokens =>
      $composableBuilder(column: $table.maxTokens, builder: (column) => column);

  GeneratedColumn<bool> get toolCallingEnabled => $composableBuilder(
    column: $table.toolCallingEnabled,
    builder: (column) => column,
  );

  GeneratedColumn<String> get memoryRetrievalMode => $composableBuilder(
    column: $table.memoryRetrievalMode,
    builder: (column) => column,
  );

  GeneratedColumn<String> get memoryRetentionPolicy => $composableBuilder(
    column: $table.memoryRetentionPolicy,
    builder: (column) => column,
  );

  GeneratedColumn<String> get scheduleMode => $composableBuilder(
    column: $table.scheduleMode,
    builder: (column) => column,
  );

  GeneratedColumn<String> get scheduleExpression => $composableBuilder(
    column: $table.scheduleExpression,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isLocalModel => $composableBuilder(
    column: $table.isLocalModel,
    builder: (column) => column,
  );

  GeneratedColumn<String> get apiCredentialRef => $composableBuilder(
    column: $table.apiCredentialRef,
    builder: (column) => column,
  );
}

class $$AgentBrainsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AgentBrainsTable,
          AgentBrainRow,
          $$AgentBrainsTableFilterComposer,
          $$AgentBrainsTableOrderingComposer,
          $$AgentBrainsTableAnnotationComposer,
          $$AgentBrainsTableCreateCompanionBuilder,
          $$AgentBrainsTableUpdateCompanionBuilder,
          (
            AgentBrainRow,
            BaseReferences<_$AppDatabase, $AgentBrainsTable, AgentBrainRow>,
          ),
          AgentBrainRow,
          PrefetchHooks Function()
        > {
  $$AgentBrainsTableTableManager(_$AppDatabase db, $AgentBrainsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AgentBrainsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AgentBrainsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AgentBrainsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> agentId = const Value.absent(),
                Value<String> provider = const Value.absent(),
                Value<String> modelName = const Value.absent(),
                Value<String> fallbackModel = const Value.absent(),
                Value<String?> primaryModelId = const Value.absent(),
                Value<String?> fallbackModelId = const Value.absent(),
                Value<String> reasoningMode = const Value.absent(),
                Value<String> planningBehavior = const Value.absent(),
                Value<String> taskDecomposition = const Value.absent(),
                Value<String> contextManagement = const Value.absent(),
                Value<String> decisionStrategy = const Value.absent(),
                Value<String> responseStyle = const Value.absent(),
                Value<String> errorHandling = const Value.absent(),
                Value<String> delegationStrategy = const Value.absent(),
                Value<double> temperature = const Value.absent(),
                Value<double> topP = const Value.absent(),
                Value<int> maxTokens = const Value.absent(),
                Value<bool> toolCallingEnabled = const Value.absent(),
                Value<String> memoryRetrievalMode = const Value.absent(),
                Value<String> memoryRetentionPolicy = const Value.absent(),
                Value<String> scheduleMode = const Value.absent(),
                Value<String> scheduleExpression = const Value.absent(),
                Value<bool> isLocalModel = const Value.absent(),
                Value<String> apiCredentialRef = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentBrainsCompanion(
                agentId: agentId,
                provider: provider,
                modelName: modelName,
                fallbackModel: fallbackModel,
                primaryModelId: primaryModelId,
                fallbackModelId: fallbackModelId,
                reasoningMode: reasoningMode,
                planningBehavior: planningBehavior,
                taskDecomposition: taskDecomposition,
                contextManagement: contextManagement,
                decisionStrategy: decisionStrategy,
                responseStyle: responseStyle,
                errorHandling: errorHandling,
                delegationStrategy: delegationStrategy,
                temperature: temperature,
                topP: topP,
                maxTokens: maxTokens,
                toolCallingEnabled: toolCallingEnabled,
                memoryRetrievalMode: memoryRetrievalMode,
                memoryRetentionPolicy: memoryRetentionPolicy,
                scheduleMode: scheduleMode,
                scheduleExpression: scheduleExpression,
                isLocalModel: isLocalModel,
                apiCredentialRef: apiCredentialRef,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String agentId,
                Value<String> provider = const Value.absent(),
                Value<String> modelName = const Value.absent(),
                Value<String> fallbackModel = const Value.absent(),
                Value<String?> primaryModelId = const Value.absent(),
                Value<String?> fallbackModelId = const Value.absent(),
                Value<String> reasoningMode = const Value.absent(),
                Value<String> planningBehavior = const Value.absent(),
                Value<String> taskDecomposition = const Value.absent(),
                Value<String> contextManagement = const Value.absent(),
                Value<String> decisionStrategy = const Value.absent(),
                Value<String> responseStyle = const Value.absent(),
                Value<String> errorHandling = const Value.absent(),
                Value<String> delegationStrategy = const Value.absent(),
                Value<double> temperature = const Value.absent(),
                Value<double> topP = const Value.absent(),
                Value<int> maxTokens = const Value.absent(),
                Value<bool> toolCallingEnabled = const Value.absent(),
                Value<String> memoryRetrievalMode = const Value.absent(),
                Value<String> memoryRetentionPolicy = const Value.absent(),
                Value<String> scheduleMode = const Value.absent(),
                Value<String> scheduleExpression = const Value.absent(),
                Value<bool> isLocalModel = const Value.absent(),
                Value<String> apiCredentialRef = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentBrainsCompanion.insert(
                agentId: agentId,
                provider: provider,
                modelName: modelName,
                fallbackModel: fallbackModel,
                primaryModelId: primaryModelId,
                fallbackModelId: fallbackModelId,
                reasoningMode: reasoningMode,
                planningBehavior: planningBehavior,
                taskDecomposition: taskDecomposition,
                contextManagement: contextManagement,
                decisionStrategy: decisionStrategy,
                responseStyle: responseStyle,
                errorHandling: errorHandling,
                delegationStrategy: delegationStrategy,
                temperature: temperature,
                topP: topP,
                maxTokens: maxTokens,
                toolCallingEnabled: toolCallingEnabled,
                memoryRetrievalMode: memoryRetrievalMode,
                memoryRetentionPolicy: memoryRetentionPolicy,
                scheduleMode: scheduleMode,
                scheduleExpression: scheduleExpression,
                isLocalModel: isLocalModel,
                apiCredentialRef: apiCredentialRef,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AgentBrainsTable, AgentBrainRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $AgentBrainsTable,
                    AgentBrainRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AgentBrainsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AgentBrainsTable,
      AgentBrainRow,
      $$AgentBrainsTableFilterComposer,
      $$AgentBrainsTableOrderingComposer,
      $$AgentBrainsTableAnnotationComposer,
      $$AgentBrainsTableCreateCompanionBuilder,
      $$AgentBrainsTableUpdateCompanionBuilder,
      (
        AgentBrainRow,
        BaseReferences<_$AppDatabase, $AgentBrainsTable, AgentBrainRow>,
      ),
      AgentBrainRow,
      PrefetchHooks Function()
    >;
typedef $$AgentPermissionsTableTableCreateCompanionBuilder =
    AgentPermissionsTableCompanion Function({
      required String agentId,
      Value<bool> readKnowledge,
      Value<bool> executeTools,
      Value<bool> canDelegate,
      Value<bool> canCommunicate,
      Value<bool> allowExternalNetwork,
      Value<bool> allowInboundInvocation,
      Value<bool> restrictToHierarchy,
      Value<bool> writeWorkspaceFiles,
      Value<bool> accessSharedKnowledge,
      Value<bool> accessMemory,
      Value<bool> allowToolWrite,
      Value<bool> allowToolDelete,
      Value<bool> allowManualExecution,
      Value<bool> allowScheduledExecution,
      Value<bool> allowEventExecution,
      Value<int> rowid,
    });
typedef $$AgentPermissionsTableTableUpdateCompanionBuilder =
    AgentPermissionsTableCompanion Function({
      Value<String> agentId,
      Value<bool> readKnowledge,
      Value<bool> executeTools,
      Value<bool> canDelegate,
      Value<bool> canCommunicate,
      Value<bool> allowExternalNetwork,
      Value<bool> allowInboundInvocation,
      Value<bool> restrictToHierarchy,
      Value<bool> writeWorkspaceFiles,
      Value<bool> accessSharedKnowledge,
      Value<bool> accessMemory,
      Value<bool> allowToolWrite,
      Value<bool> allowToolDelete,
      Value<bool> allowManualExecution,
      Value<bool> allowScheduledExecution,
      Value<bool> allowEventExecution,
      Value<int> rowid,
    });

class $$AgentPermissionsTableTableFilterComposer
    extends Composer<_$AppDatabase, $AgentPermissionsTableTable> {
  $$AgentPermissionsTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get readKnowledge => $composableBuilder(
    column: $table.readKnowledge,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get executeTools => $composableBuilder(
    column: $table.executeTools,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get canDelegate => $composableBuilder(
    column: $table.canDelegate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get canCommunicate => $composableBuilder(
    column: $table.canCommunicate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get allowExternalNetwork => $composableBuilder(
    column: $table.allowExternalNetwork,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get allowInboundInvocation => $composableBuilder(
    column: $table.allowInboundInvocation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get restrictToHierarchy => $composableBuilder(
    column: $table.restrictToHierarchy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get writeWorkspaceFiles => $composableBuilder(
    column: $table.writeWorkspaceFiles,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get accessSharedKnowledge => $composableBuilder(
    column: $table.accessSharedKnowledge,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get accessMemory => $composableBuilder(
    column: $table.accessMemory,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get allowToolWrite => $composableBuilder(
    column: $table.allowToolWrite,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get allowToolDelete => $composableBuilder(
    column: $table.allowToolDelete,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get allowManualExecution => $composableBuilder(
    column: $table.allowManualExecution,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get allowScheduledExecution => $composableBuilder(
    column: $table.allowScheduledExecution,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get allowEventExecution => $composableBuilder(
    column: $table.allowEventExecution,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AgentPermissionsTableTableOrderingComposer
    extends Composer<_$AppDatabase, $AgentPermissionsTableTable> {
  $$AgentPermissionsTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get readKnowledge => $composableBuilder(
    column: $table.readKnowledge,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get executeTools => $composableBuilder(
    column: $table.executeTools,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get canDelegate => $composableBuilder(
    column: $table.canDelegate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get canCommunicate => $composableBuilder(
    column: $table.canCommunicate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get allowExternalNetwork => $composableBuilder(
    column: $table.allowExternalNetwork,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get allowInboundInvocation => $composableBuilder(
    column: $table.allowInboundInvocation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get restrictToHierarchy => $composableBuilder(
    column: $table.restrictToHierarchy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get writeWorkspaceFiles => $composableBuilder(
    column: $table.writeWorkspaceFiles,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get accessSharedKnowledge => $composableBuilder(
    column: $table.accessSharedKnowledge,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get accessMemory => $composableBuilder(
    column: $table.accessMemory,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get allowToolWrite => $composableBuilder(
    column: $table.allowToolWrite,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get allowToolDelete => $composableBuilder(
    column: $table.allowToolDelete,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get allowManualExecution => $composableBuilder(
    column: $table.allowManualExecution,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get allowScheduledExecution => $composableBuilder(
    column: $table.allowScheduledExecution,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get allowEventExecution => $composableBuilder(
    column: $table.allowEventExecution,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AgentPermissionsTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $AgentPermissionsTableTable> {
  $$AgentPermissionsTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get agentId =>
      $composableBuilder(column: $table.agentId, builder: (column) => column);

  GeneratedColumn<bool> get readKnowledge => $composableBuilder(
    column: $table.readKnowledge,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get executeTools => $composableBuilder(
    column: $table.executeTools,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get canDelegate => $composableBuilder(
    column: $table.canDelegate,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get canCommunicate => $composableBuilder(
    column: $table.canCommunicate,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get allowExternalNetwork => $composableBuilder(
    column: $table.allowExternalNetwork,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get allowInboundInvocation => $composableBuilder(
    column: $table.allowInboundInvocation,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get restrictToHierarchy => $composableBuilder(
    column: $table.restrictToHierarchy,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get writeWorkspaceFiles => $composableBuilder(
    column: $table.writeWorkspaceFiles,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get accessSharedKnowledge => $composableBuilder(
    column: $table.accessSharedKnowledge,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get accessMemory => $composableBuilder(
    column: $table.accessMemory,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get allowToolWrite => $composableBuilder(
    column: $table.allowToolWrite,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get allowToolDelete => $composableBuilder(
    column: $table.allowToolDelete,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get allowManualExecution => $composableBuilder(
    column: $table.allowManualExecution,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get allowScheduledExecution => $composableBuilder(
    column: $table.allowScheduledExecution,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get allowEventExecution => $composableBuilder(
    column: $table.allowEventExecution,
    builder: (column) => column,
  );
}

class $$AgentPermissionsTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AgentPermissionsTableTable,
          AgentPermissionsRow,
          $$AgentPermissionsTableTableFilterComposer,
          $$AgentPermissionsTableTableOrderingComposer,
          $$AgentPermissionsTableTableAnnotationComposer,
          $$AgentPermissionsTableTableCreateCompanionBuilder,
          $$AgentPermissionsTableTableUpdateCompanionBuilder,
          (
            AgentPermissionsRow,
            BaseReferences<
              _$AppDatabase,
              $AgentPermissionsTableTable,
              AgentPermissionsRow
            >,
          ),
          AgentPermissionsRow,
          PrefetchHooks Function()
        > {
  $$AgentPermissionsTableTableTableManager(
    _$AppDatabase db,
    $AgentPermissionsTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AgentPermissionsTableTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$AgentPermissionsTableTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$AgentPermissionsTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> agentId = const Value.absent(),
                Value<bool> readKnowledge = const Value.absent(),
                Value<bool> executeTools = const Value.absent(),
                Value<bool> canDelegate = const Value.absent(),
                Value<bool> canCommunicate = const Value.absent(),
                Value<bool> allowExternalNetwork = const Value.absent(),
                Value<bool> allowInboundInvocation = const Value.absent(),
                Value<bool> restrictToHierarchy = const Value.absent(),
                Value<bool> writeWorkspaceFiles = const Value.absent(),
                Value<bool> accessSharedKnowledge = const Value.absent(),
                Value<bool> accessMemory = const Value.absent(),
                Value<bool> allowToolWrite = const Value.absent(),
                Value<bool> allowToolDelete = const Value.absent(),
                Value<bool> allowManualExecution = const Value.absent(),
                Value<bool> allowScheduledExecution = const Value.absent(),
                Value<bool> allowEventExecution = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentPermissionsTableCompanion(
                agentId: agentId,
                readKnowledge: readKnowledge,
                executeTools: executeTools,
                canDelegate: canDelegate,
                canCommunicate: canCommunicate,
                allowExternalNetwork: allowExternalNetwork,
                allowInboundInvocation: allowInboundInvocation,
                restrictToHierarchy: restrictToHierarchy,
                writeWorkspaceFiles: writeWorkspaceFiles,
                accessSharedKnowledge: accessSharedKnowledge,
                accessMemory: accessMemory,
                allowToolWrite: allowToolWrite,
                allowToolDelete: allowToolDelete,
                allowManualExecution: allowManualExecution,
                allowScheduledExecution: allowScheduledExecution,
                allowEventExecution: allowEventExecution,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String agentId,
                Value<bool> readKnowledge = const Value.absent(),
                Value<bool> executeTools = const Value.absent(),
                Value<bool> canDelegate = const Value.absent(),
                Value<bool> canCommunicate = const Value.absent(),
                Value<bool> allowExternalNetwork = const Value.absent(),
                Value<bool> allowInboundInvocation = const Value.absent(),
                Value<bool> restrictToHierarchy = const Value.absent(),
                Value<bool> writeWorkspaceFiles = const Value.absent(),
                Value<bool> accessSharedKnowledge = const Value.absent(),
                Value<bool> accessMemory = const Value.absent(),
                Value<bool> allowToolWrite = const Value.absent(),
                Value<bool> allowToolDelete = const Value.absent(),
                Value<bool> allowManualExecution = const Value.absent(),
                Value<bool> allowScheduledExecution = const Value.absent(),
                Value<bool> allowEventExecution = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentPermissionsTableCompanion.insert(
                agentId: agentId,
                readKnowledge: readKnowledge,
                executeTools: executeTools,
                canDelegate: canDelegate,
                canCommunicate: canCommunicate,
                allowExternalNetwork: allowExternalNetwork,
                allowInboundInvocation: allowInboundInvocation,
                restrictToHierarchy: restrictToHierarchy,
                writeWorkspaceFiles: writeWorkspaceFiles,
                accessSharedKnowledge: accessSharedKnowledge,
                accessMemory: accessMemory,
                allowToolWrite: allowToolWrite,
                allowToolDelete: allowToolDelete,
                allowManualExecution: allowManualExecution,
                allowScheduledExecution: allowScheduledExecution,
                allowEventExecution: allowEventExecution,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AgentPermissionsTableTable, AgentPermissionsRow>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $AgentPermissionsTableTable,
                    AgentPermissionsRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AgentPermissionsTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AgentPermissionsTableTable,
      AgentPermissionsRow,
      $$AgentPermissionsTableTableFilterComposer,
      $$AgentPermissionsTableTableOrderingComposer,
      $$AgentPermissionsTableTableAnnotationComposer,
      $$AgentPermissionsTableTableCreateCompanionBuilder,
      $$AgentPermissionsTableTableUpdateCompanionBuilder,
      (
        AgentPermissionsRow,
        BaseReferences<
          _$AppDatabase,
          $AgentPermissionsTableTable,
          AgentPermissionsRow
        >,
      ),
      AgentPermissionsRow,
      PrefetchHooks Function()
    >;
typedef $$AgentMemoriesTableCreateCompanionBuilder =
    AgentMemoriesCompanion Function({
      required String id,
      required String agentId,
      required String title,
      required String content,
      required String category,
      Value<String> tier,
      Value<String> source,
      required int createdAt,
      Value<int?> updatedAt,
      Value<int> rowid,
    });
typedef $$AgentMemoriesTableUpdateCompanionBuilder =
    AgentMemoriesCompanion Function({
      Value<String> id,
      Value<String> agentId,
      Value<String> title,
      Value<String> content,
      Value<String> category,
      Value<String> tier,
      Value<String> source,
      Value<int> createdAt,
      Value<int?> updatedAt,
      Value<int> rowid,
    });

class $$AgentMemoriesTableFilterComposer
    extends Composer<_$AppDatabase, $AgentMemoriesTable> {
  $$AgentMemoriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tier => $composableBuilder(
    column: $table.tier,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AgentMemoriesTableOrderingComposer
    extends Composer<_$AppDatabase, $AgentMemoriesTable> {
  $$AgentMemoriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tier => $composableBuilder(
    column: $table.tier,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AgentMemoriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $AgentMemoriesTable> {
  $$AgentMemoriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get agentId =>
      $composableBuilder(column: $table.agentId, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<String> get tier =>
      $composableBuilder(column: $table.tier, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$AgentMemoriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AgentMemoriesTable,
          AgentMemoryRow,
          $$AgentMemoriesTableFilterComposer,
          $$AgentMemoriesTableOrderingComposer,
          $$AgentMemoriesTableAnnotationComposer,
          $$AgentMemoriesTableCreateCompanionBuilder,
          $$AgentMemoriesTableUpdateCompanionBuilder,
          (
            AgentMemoryRow,
            BaseReferences<_$AppDatabase, $AgentMemoriesTable, AgentMemoryRow>,
          ),
          AgentMemoryRow,
          PrefetchHooks Function()
        > {
  $$AgentMemoriesTableTableManager(_$AppDatabase db, $AgentMemoriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AgentMemoriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AgentMemoriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AgentMemoriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> agentId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> content = const Value.absent(),
                Value<String> category = const Value.absent(),
                Value<String> tier = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int?> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentMemoriesCompanion(
                id: id,
                agentId: agentId,
                title: title,
                content: content,
                category: category,
                tier: tier,
                source: source,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String agentId,
                required String title,
                required String content,
                required String category,
                Value<String> tier = const Value.absent(),
                Value<String> source = const Value.absent(),
                required int createdAt,
                Value<int?> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentMemoriesCompanion.insert(
                id: id,
                agentId: agentId,
                title: title,
                content: content,
                category: category,
                tier: tier,
                source: source,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AgentMemoriesTable, AgentMemoryRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $AgentMemoriesTable,
                    AgentMemoryRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AgentMemoriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AgentMemoriesTable,
      AgentMemoryRow,
      $$AgentMemoriesTableFilterComposer,
      $$AgentMemoriesTableOrderingComposer,
      $$AgentMemoriesTableAnnotationComposer,
      $$AgentMemoriesTableCreateCompanionBuilder,
      $$AgentMemoriesTableUpdateCompanionBuilder,
      (
        AgentMemoryRow,
        BaseReferences<_$AppDatabase, $AgentMemoriesTable, AgentMemoryRow>,
      ),
      AgentMemoryRow,
      PrefetchHooks Function()
    >;
typedef $$AgentConversationsTableCreateCompanionBuilder =
    AgentConversationsCompanion Function({
      required String id,
      required String agentId,
      required String title,
      Value<String> channel,
      Value<String?> peerAgentId,
      required int updatedAt,
      Value<int> rowid,
    });
typedef $$AgentConversationsTableUpdateCompanionBuilder =
    AgentConversationsCompanion Function({
      Value<String> id,
      Value<String> agentId,
      Value<String> title,
      Value<String> channel,
      Value<String?> peerAgentId,
      Value<int> updatedAt,
      Value<int> rowid,
    });

class $$AgentConversationsTableFilterComposer
    extends Composer<_$AppDatabase, $AgentConversationsTable> {
  $$AgentConversationsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get channel => $composableBuilder(
    column: $table.channel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get peerAgentId => $composableBuilder(
    column: $table.peerAgentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AgentConversationsTableOrderingComposer
    extends Composer<_$AppDatabase, $AgentConversationsTable> {
  $$AgentConversationsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get channel => $composableBuilder(
    column: $table.channel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get peerAgentId => $composableBuilder(
    column: $table.peerAgentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AgentConversationsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AgentConversationsTable> {
  $$AgentConversationsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get agentId =>
      $composableBuilder(column: $table.agentId, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get channel =>
      $composableBuilder(column: $table.channel, builder: (column) => column);

  GeneratedColumn<String> get peerAgentId => $composableBuilder(
    column: $table.peerAgentId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$AgentConversationsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AgentConversationsTable,
          AgentConversationRow,
          $$AgentConversationsTableFilterComposer,
          $$AgentConversationsTableOrderingComposer,
          $$AgentConversationsTableAnnotationComposer,
          $$AgentConversationsTableCreateCompanionBuilder,
          $$AgentConversationsTableUpdateCompanionBuilder,
          (
            AgentConversationRow,
            BaseReferences<
              _$AppDatabase,
              $AgentConversationsTable,
              AgentConversationRow
            >,
          ),
          AgentConversationRow,
          PrefetchHooks Function()
        > {
  $$AgentConversationsTableTableManager(
    _$AppDatabase db,
    $AgentConversationsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AgentConversationsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AgentConversationsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AgentConversationsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> agentId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> channel = const Value.absent(),
                Value<String?> peerAgentId = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentConversationsCompanion(
                id: id,
                agentId: agentId,
                title: title,
                channel: channel,
                peerAgentId: peerAgentId,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String agentId,
                required String title,
                Value<String> channel = const Value.absent(),
                Value<String?> peerAgentId = const Value.absent(),
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => AgentConversationsCompanion.insert(
                id: id,
                agentId: agentId,
                title: title,
                channel: channel,
                peerAgentId: peerAgentId,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AgentConversationsTable, AgentConversationRow>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $AgentConversationsTable,
                    AgentConversationRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AgentConversationsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AgentConversationsTable,
      AgentConversationRow,
      $$AgentConversationsTableFilterComposer,
      $$AgentConversationsTableOrderingComposer,
      $$AgentConversationsTableAnnotationComposer,
      $$AgentConversationsTableCreateCompanionBuilder,
      $$AgentConversationsTableUpdateCompanionBuilder,
      (
        AgentConversationRow,
        BaseReferences<
          _$AppDatabase,
          $AgentConversationsTable,
          AgentConversationRow
        >,
      ),
      AgentConversationRow,
      PrefetchHooks Function()
    >;
typedef $$AgentMessagesTableCreateCompanionBuilder =
    AgentMessagesCompanion Function({
      required String id,
      required String conversationId,
      required String role,
      required String content,
      Value<String?> modelRef,
      required int createdAt,
      Value<int> rowid,
    });
typedef $$AgentMessagesTableUpdateCompanionBuilder =
    AgentMessagesCompanion Function({
      Value<String> id,
      Value<String> conversationId,
      Value<String> role,
      Value<String> content,
      Value<String?> modelRef,
      Value<int> createdAt,
      Value<int> rowid,
    });

class $$AgentMessagesTableFilterComposer
    extends Composer<_$AppDatabase, $AgentMessagesTable> {
  $$AgentMessagesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get modelRef => $composableBuilder(
    column: $table.modelRef,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AgentMessagesTableOrderingComposer
    extends Composer<_$AppDatabase, $AgentMessagesTable> {
  $$AgentMessagesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modelRef => $composableBuilder(
    column: $table.modelRef,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AgentMessagesTableAnnotationComposer
    extends Composer<_$AppDatabase, $AgentMessagesTable> {
  $$AgentMessagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get role =>
      $composableBuilder(column: $table.role, builder: (column) => column);

  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<String> get modelRef =>
      $composableBuilder(column: $table.modelRef, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$AgentMessagesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AgentMessagesTable,
          AgentMessageRow,
          $$AgentMessagesTableFilterComposer,
          $$AgentMessagesTableOrderingComposer,
          $$AgentMessagesTableAnnotationComposer,
          $$AgentMessagesTableCreateCompanionBuilder,
          $$AgentMessagesTableUpdateCompanionBuilder,
          (
            AgentMessageRow,
            BaseReferences<_$AppDatabase, $AgentMessagesTable, AgentMessageRow>,
          ),
          AgentMessageRow,
          PrefetchHooks Function()
        > {
  $$AgentMessagesTableTableManager(_$AppDatabase db, $AgentMessagesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AgentMessagesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AgentMessagesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AgentMessagesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> conversationId = const Value.absent(),
                Value<String> role = const Value.absent(),
                Value<String> content = const Value.absent(),
                Value<String?> modelRef = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentMessagesCompanion(
                id: id,
                conversationId: conversationId,
                role: role,
                content: content,
                modelRef: modelRef,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String conversationId,
                required String role,
                required String content,
                Value<String?> modelRef = const Value.absent(),
                required int createdAt,
                Value<int> rowid = const Value.absent(),
              }) => AgentMessagesCompanion.insert(
                id: id,
                conversationId: conversationId,
                role: role,
                content: content,
                modelRef: modelRef,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AgentMessagesTable, AgentMessageRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $AgentMessagesTable,
                    AgentMessageRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AgentMessagesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AgentMessagesTable,
      AgentMessageRow,
      $$AgentMessagesTableFilterComposer,
      $$AgentMessagesTableOrderingComposer,
      $$AgentMessagesTableAnnotationComposer,
      $$AgentMessagesTableCreateCompanionBuilder,
      $$AgentMessagesTableUpdateCompanionBuilder,
      (
        AgentMessageRow,
        BaseReferences<_$AppDatabase, $AgentMessagesTable, AgentMessageRow>,
      ),
      AgentMessageRow,
      PrefetchHooks Function()
    >;
typedef $$AgentSkillsTableCreateCompanionBuilder =
    AgentSkillsCompanion Function({
      required String id,
      required String agentId,
      required String name,
      required String description,
      Value<bool> enabled,
      Value<String> instructions,
      Value<String> version,
      Value<String> source,
      Value<String> filesJson,
      Value<int> rowid,
    });
typedef $$AgentSkillsTableUpdateCompanionBuilder =
    AgentSkillsCompanion Function({
      Value<String> id,
      Value<String> agentId,
      Value<String> name,
      Value<String> description,
      Value<bool> enabled,
      Value<String> instructions,
      Value<String> version,
      Value<String> source,
      Value<String> filesJson,
      Value<int> rowid,
    });

class $$AgentSkillsTableFilterComposer
    extends Composer<_$AppDatabase, $AgentSkillsTable> {
  $$AgentSkillsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get instructions => $composableBuilder(
    column: $table.instructions,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get filesJson => $composableBuilder(
    column: $table.filesJson,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AgentSkillsTableOrderingComposer
    extends Composer<_$AppDatabase, $AgentSkillsTable> {
  $$AgentSkillsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get instructions => $composableBuilder(
    column: $table.instructions,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get filesJson => $composableBuilder(
    column: $table.filesJson,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AgentSkillsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AgentSkillsTable> {
  $$AgentSkillsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get agentId =>
      $composableBuilder(column: $table.agentId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get enabled =>
      $composableBuilder(column: $table.enabled, builder: (column) => column);

  GeneratedColumn<String> get instructions => $composableBuilder(
    column: $table.instructions,
    builder: (column) => column,
  );

  GeneratedColumn<String> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get filesJson =>
      $composableBuilder(column: $table.filesJson, builder: (column) => column);
}

class $$AgentSkillsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AgentSkillsTable,
          AgentSkillRow,
          $$AgentSkillsTableFilterComposer,
          $$AgentSkillsTableOrderingComposer,
          $$AgentSkillsTableAnnotationComposer,
          $$AgentSkillsTableCreateCompanionBuilder,
          $$AgentSkillsTableUpdateCompanionBuilder,
          (
            AgentSkillRow,
            BaseReferences<_$AppDatabase, $AgentSkillsTable, AgentSkillRow>,
          ),
          AgentSkillRow,
          PrefetchHooks Function()
        > {
  $$AgentSkillsTableTableManager(_$AppDatabase db, $AgentSkillsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AgentSkillsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AgentSkillsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AgentSkillsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> agentId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> description = const Value.absent(),
                Value<bool> enabled = const Value.absent(),
                Value<String> instructions = const Value.absent(),
                Value<String> version = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String> filesJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentSkillsCompanion(
                id: id,
                agentId: agentId,
                name: name,
                description: description,
                enabled: enabled,
                instructions: instructions,
                version: version,
                source: source,
                filesJson: filesJson,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String agentId,
                required String name,
                required String description,
                Value<bool> enabled = const Value.absent(),
                Value<String> instructions = const Value.absent(),
                Value<String> version = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String> filesJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentSkillsCompanion.insert(
                id: id,
                agentId: agentId,
                name: name,
                description: description,
                enabled: enabled,
                instructions: instructions,
                version: version,
                source: source,
                filesJson: filesJson,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AgentSkillsTable, AgentSkillRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $AgentSkillsTable,
                    AgentSkillRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AgentSkillsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AgentSkillsTable,
      AgentSkillRow,
      $$AgentSkillsTableFilterComposer,
      $$AgentSkillsTableOrderingComposer,
      $$AgentSkillsTableAnnotationComposer,
      $$AgentSkillsTableCreateCompanionBuilder,
      $$AgentSkillsTableUpdateCompanionBuilder,
      (
        AgentSkillRow,
        BaseReferences<_$AppDatabase, $AgentSkillsTable, AgentSkillRow>,
      ),
      AgentSkillRow,
      PrefetchHooks Function()
    >;
typedef $$AgentToolsTableCreateCompanionBuilder = AgentToolsCompanion Function({
  required String id,
  required String agentId,
  required String name,
  required String description,
  Value<bool> enabled,
  Value<String> permissionLevel,
  Value<String> inputSchemaJson,
  Value<String> source,
  Value<String> configJson,
  Value<String?> lastResult,
  Value<int> rowid,
});
typedef $$AgentToolsTableUpdateCompanionBuilder = AgentToolsCompanion Function({
  Value<String> id,
  Value<String> agentId,
  Value<String> name,
  Value<String> description,
  Value<bool> enabled,
  Value<String> permissionLevel,
  Value<String> inputSchemaJson,
  Value<String> source,
  Value<String> configJson,
  Value<String?> lastResult,
  Value<int> rowid,
});

class $$AgentToolsTableFilterComposer
    extends Composer<_$AppDatabase, $AgentToolsTable> {
  $$AgentToolsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get permissionLevel => $composableBuilder(
    column: $table.permissionLevel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get inputSchemaJson => $composableBuilder(
    column: $table.inputSchemaJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get configJson => $composableBuilder(
    column: $table.configJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastResult => $composableBuilder(
    column: $table.lastResult,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AgentToolsTableOrderingComposer
    extends Composer<_$AppDatabase, $AgentToolsTable> {
  $$AgentToolsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get permissionLevel => $composableBuilder(
    column: $table.permissionLevel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get inputSchemaJson => $composableBuilder(
    column: $table.inputSchemaJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get configJson => $composableBuilder(
    column: $table.configJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastResult => $composableBuilder(
    column: $table.lastResult,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AgentToolsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AgentToolsTable> {
  $$AgentToolsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get agentId =>
      $composableBuilder(column: $table.agentId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get enabled =>
      $composableBuilder(column: $table.enabled, builder: (column) => column);

  GeneratedColumn<String> get permissionLevel => $composableBuilder(
    column: $table.permissionLevel,
    builder: (column) => column,
  );

  GeneratedColumn<String> get inputSchemaJson => $composableBuilder(
    column: $table.inputSchemaJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get configJson => $composableBuilder(
    column: $table.configJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastResult => $composableBuilder(
    column: $table.lastResult,
    builder: (column) => column,
  );
}

class $$AgentToolsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AgentToolsTable,
          AgentToolRow,
          $$AgentToolsTableFilterComposer,
          $$AgentToolsTableOrderingComposer,
          $$AgentToolsTableAnnotationComposer,
          $$AgentToolsTableCreateCompanionBuilder,
          $$AgentToolsTableUpdateCompanionBuilder,
          (
            AgentToolRow,
            BaseReferences<_$AppDatabase, $AgentToolsTable, AgentToolRow>,
          ),
          AgentToolRow,
          PrefetchHooks Function()
        > {
  $$AgentToolsTableTableManager(_$AppDatabase db, $AgentToolsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AgentToolsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AgentToolsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AgentToolsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> agentId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> description = const Value.absent(),
                Value<bool> enabled = const Value.absent(),
                Value<String> permissionLevel = const Value.absent(),
                Value<String> inputSchemaJson = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String> configJson = const Value.absent(),
                Value<String?> lastResult = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentToolsCompanion(
                id: id,
                agentId: agentId,
                name: name,
                description: description,
                enabled: enabled,
                permissionLevel: permissionLevel,
                inputSchemaJson: inputSchemaJson,
                source: source,
                configJson: configJson,
                lastResult: lastResult,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String agentId,
                required String name,
                required String description,
                Value<bool> enabled = const Value.absent(),
                Value<String> permissionLevel = const Value.absent(),
                Value<String> inputSchemaJson = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String> configJson = const Value.absent(),
                Value<String?> lastResult = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentToolsCompanion.insert(
                id: id,
                agentId: agentId,
                name: name,
                description: description,
                enabled: enabled,
                permissionLevel: permissionLevel,
                inputSchemaJson: inputSchemaJson,
                source: source,
                configJson: configJson,
                lastResult: lastResult,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AgentToolsTable, AgentToolRow>(table),
                  BaseReferences<_$AppDatabase, $AgentToolsTable, AgentToolRow>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AgentToolsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AgentToolsTable,
      AgentToolRow,
      $$AgentToolsTableFilterComposer,
      $$AgentToolsTableOrderingComposer,
      $$AgentToolsTableAnnotationComposer,
      $$AgentToolsTableCreateCompanionBuilder,
      $$AgentToolsTableUpdateCompanionBuilder,
      (
        AgentToolRow,
        BaseReferences<_$AppDatabase, $AgentToolsTable, AgentToolRow>,
      ),
      AgentToolRow,
      PrefetchHooks Function()
    >;
typedef $$AgentMcpServersTableCreateCompanionBuilder =
    AgentMcpServersCompanion Function({
      required String id,
      required String agentId,
      required String name,
      required String endpoint,
      Value<String> status,
      Value<String> toolsSummary,
      Value<String> description,
      Value<String> transport,
      Value<String> argsJson,
      Value<String> envJson,
      Value<String> authHeader,
      Value<bool> enabled,
      Value<String> discoveredToolsJson,
      Value<String> discoveredResourcesJson,
      Value<String> discoveredPromptsJson,
      Value<String?> lastError,
      Value<int?> lastCheckedAt,
      Value<int> rowid,
    });
typedef $$AgentMcpServersTableUpdateCompanionBuilder =
    AgentMcpServersCompanion Function({
      Value<String> id,
      Value<String> agentId,
      Value<String> name,
      Value<String> endpoint,
      Value<String> status,
      Value<String> toolsSummary,
      Value<String> description,
      Value<String> transport,
      Value<String> argsJson,
      Value<String> envJson,
      Value<String> authHeader,
      Value<bool> enabled,
      Value<String> discoveredToolsJson,
      Value<String> discoveredResourcesJson,
      Value<String> discoveredPromptsJson,
      Value<String?> lastError,
      Value<int?> lastCheckedAt,
      Value<int> rowid,
    });

class $$AgentMcpServersTableFilterComposer
    extends Composer<_$AppDatabase, $AgentMcpServersTable> {
  $$AgentMcpServersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get endpoint => $composableBuilder(
    column: $table.endpoint,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get toolsSummary => $composableBuilder(
    column: $table.toolsSummary,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get transport => $composableBuilder(
    column: $table.transport,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get argsJson => $composableBuilder(
    column: $table.argsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get envJson => $composableBuilder(
    column: $table.envJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get authHeader => $composableBuilder(
    column: $table.authHeader,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get discoveredToolsJson => $composableBuilder(
    column: $table.discoveredToolsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get discoveredResourcesJson => $composableBuilder(
    column: $table.discoveredResourcesJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get discoveredPromptsJson => $composableBuilder(
    column: $table.discoveredPromptsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastCheckedAt => $composableBuilder(
    column: $table.lastCheckedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AgentMcpServersTableOrderingComposer
    extends Composer<_$AppDatabase, $AgentMcpServersTable> {
  $$AgentMcpServersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get endpoint => $composableBuilder(
    column: $table.endpoint,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get toolsSummary => $composableBuilder(
    column: $table.toolsSummary,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get transport => $composableBuilder(
    column: $table.transport,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get argsJson => $composableBuilder(
    column: $table.argsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get envJson => $composableBuilder(
    column: $table.envJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get authHeader => $composableBuilder(
    column: $table.authHeader,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get discoveredToolsJson => $composableBuilder(
    column: $table.discoveredToolsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get discoveredResourcesJson => $composableBuilder(
    column: $table.discoveredResourcesJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get discoveredPromptsJson => $composableBuilder(
    column: $table.discoveredPromptsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastCheckedAt => $composableBuilder(
    column: $table.lastCheckedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AgentMcpServersTableAnnotationComposer
    extends Composer<_$AppDatabase, $AgentMcpServersTable> {
  $$AgentMcpServersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get agentId =>
      $composableBuilder(column: $table.agentId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get endpoint =>
      $composableBuilder(column: $table.endpoint, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get toolsSummary => $composableBuilder(
    column: $table.toolsSummary,
    builder: (column) => column,
  );

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<String> get transport =>
      $composableBuilder(column: $table.transport, builder: (column) => column);

  GeneratedColumn<String> get argsJson =>
      $composableBuilder(column: $table.argsJson, builder: (column) => column);

  GeneratedColumn<String> get envJson =>
      $composableBuilder(column: $table.envJson, builder: (column) => column);

  GeneratedColumn<String> get authHeader => $composableBuilder(
    column: $table.authHeader,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get enabled =>
      $composableBuilder(column: $table.enabled, builder: (column) => column);

  GeneratedColumn<String> get discoveredToolsJson => $composableBuilder(
    column: $table.discoveredToolsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get discoveredResourcesJson => $composableBuilder(
    column: $table.discoveredResourcesJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get discoveredPromptsJson => $composableBuilder(
    column: $table.discoveredPromptsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastError =>
      $composableBuilder(column: $table.lastError, builder: (column) => column);

  GeneratedColumn<int> get lastCheckedAt => $composableBuilder(
    column: $table.lastCheckedAt,
    builder: (column) => column,
  );
}

class $$AgentMcpServersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AgentMcpServersTable,
          AgentMcpServerRow,
          $$AgentMcpServersTableFilterComposer,
          $$AgentMcpServersTableOrderingComposer,
          $$AgentMcpServersTableAnnotationComposer,
          $$AgentMcpServersTableCreateCompanionBuilder,
          $$AgentMcpServersTableUpdateCompanionBuilder,
          (
            AgentMcpServerRow,
            BaseReferences<
              _$AppDatabase,
              $AgentMcpServersTable,
              AgentMcpServerRow
            >,
          ),
          AgentMcpServerRow,
          PrefetchHooks Function()
        > {
  $$AgentMcpServersTableTableManager(
    _$AppDatabase db,
    $AgentMcpServersTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AgentMcpServersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AgentMcpServersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AgentMcpServersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> agentId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> endpoint = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String> toolsSummary = const Value.absent(),
                Value<String> description = const Value.absent(),
                Value<String> transport = const Value.absent(),
                Value<String> argsJson = const Value.absent(),
                Value<String> envJson = const Value.absent(),
                Value<String> authHeader = const Value.absent(),
                Value<bool> enabled = const Value.absent(),
                Value<String> discoveredToolsJson = const Value.absent(),
                Value<String> discoveredResourcesJson = const Value.absent(),
                Value<String> discoveredPromptsJson = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
                Value<int?> lastCheckedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentMcpServersCompanion(
                id: id,
                agentId: agentId,
                name: name,
                endpoint: endpoint,
                status: status,
                toolsSummary: toolsSummary,
                description: description,
                transport: transport,
                argsJson: argsJson,
                envJson: envJson,
                authHeader: authHeader,
                enabled: enabled,
                discoveredToolsJson: discoveredToolsJson,
                discoveredResourcesJson: discoveredResourcesJson,
                discoveredPromptsJson: discoveredPromptsJson,
                lastError: lastError,
                lastCheckedAt: lastCheckedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String agentId,
                required String name,
                required String endpoint,
                Value<String> status = const Value.absent(),
                Value<String> toolsSummary = const Value.absent(),
                Value<String> description = const Value.absent(),
                Value<String> transport = const Value.absent(),
                Value<String> argsJson = const Value.absent(),
                Value<String> envJson = const Value.absent(),
                Value<String> authHeader = const Value.absent(),
                Value<bool> enabled = const Value.absent(),
                Value<String> discoveredToolsJson = const Value.absent(),
                Value<String> discoveredResourcesJson = const Value.absent(),
                Value<String> discoveredPromptsJson = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
                Value<int?> lastCheckedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentMcpServersCompanion.insert(
                id: id,
                agentId: agentId,
                name: name,
                endpoint: endpoint,
                status: status,
                toolsSummary: toolsSummary,
                description: description,
                transport: transport,
                argsJson: argsJson,
                envJson: envJson,
                authHeader: authHeader,
                enabled: enabled,
                discoveredToolsJson: discoveredToolsJson,
                discoveredResourcesJson: discoveredResourcesJson,
                discoveredPromptsJson: discoveredPromptsJson,
                lastError: lastError,
                lastCheckedAt: lastCheckedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AgentMcpServersTable, AgentMcpServerRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $AgentMcpServersTable,
                    AgentMcpServerRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AgentMcpServersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AgentMcpServersTable,
      AgentMcpServerRow,
      $$AgentMcpServersTableFilterComposer,
      $$AgentMcpServersTableOrderingComposer,
      $$AgentMcpServersTableAnnotationComposer,
      $$AgentMcpServersTableCreateCompanionBuilder,
      $$AgentMcpServersTableUpdateCompanionBuilder,
      (
        AgentMcpServerRow,
        BaseReferences<_$AppDatabase, $AgentMcpServersTable, AgentMcpServerRow>,
      ),
      AgentMcpServerRow,
      PrefetchHooks Function()
    >;
typedef $$AgentKnowledgeFilesTableCreateCompanionBuilder =
    AgentKnowledgeFilesCompanion Function({
      required String id,
      required String agentId,
      required String name,
      required String sourceType,
      required String sizeLabel,
      Value<bool> indexed,
      Value<String> filePath,
      Value<String> contentExcerpt,
      Value<String?> indexError,
      Value<int> rowid,
    });
typedef $$AgentKnowledgeFilesTableUpdateCompanionBuilder =
    AgentKnowledgeFilesCompanion Function({
      Value<String> id,
      Value<String> agentId,
      Value<String> name,
      Value<String> sourceType,
      Value<String> sizeLabel,
      Value<bool> indexed,
      Value<String> filePath,
      Value<String> contentExcerpt,
      Value<String?> indexError,
      Value<int> rowid,
    });

class $$AgentKnowledgeFilesTableFilterComposer
    extends Composer<_$AppDatabase, $AgentKnowledgeFilesTable> {
  $$AgentKnowledgeFilesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceType => $composableBuilder(
    column: $table.sourceType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sizeLabel => $composableBuilder(
    column: $table.sizeLabel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get indexed => $composableBuilder(
    column: $table.indexed,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get filePath => $composableBuilder(
    column: $table.filePath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get contentExcerpt => $composableBuilder(
    column: $table.contentExcerpt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get indexError => $composableBuilder(
    column: $table.indexError,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AgentKnowledgeFilesTableOrderingComposer
    extends Composer<_$AppDatabase, $AgentKnowledgeFilesTable> {
  $$AgentKnowledgeFilesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceType => $composableBuilder(
    column: $table.sourceType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sizeLabel => $composableBuilder(
    column: $table.sizeLabel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get indexed => $composableBuilder(
    column: $table.indexed,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get filePath => $composableBuilder(
    column: $table.filePath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get contentExcerpt => $composableBuilder(
    column: $table.contentExcerpt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get indexError => $composableBuilder(
    column: $table.indexError,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AgentKnowledgeFilesTableAnnotationComposer
    extends Composer<_$AppDatabase, $AgentKnowledgeFilesTable> {
  $$AgentKnowledgeFilesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get agentId =>
      $composableBuilder(column: $table.agentId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get sourceType => $composableBuilder(
    column: $table.sourceType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sizeLabel =>
      $composableBuilder(column: $table.sizeLabel, builder: (column) => column);

  GeneratedColumn<bool> get indexed =>
      $composableBuilder(column: $table.indexed, builder: (column) => column);

  GeneratedColumn<String> get filePath =>
      $composableBuilder(column: $table.filePath, builder: (column) => column);

  GeneratedColumn<String> get contentExcerpt => $composableBuilder(
    column: $table.contentExcerpt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get indexError => $composableBuilder(
    column: $table.indexError,
    builder: (column) => column,
  );
}

class $$AgentKnowledgeFilesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AgentKnowledgeFilesTable,
          AgentKnowledgeFileRow,
          $$AgentKnowledgeFilesTableFilterComposer,
          $$AgentKnowledgeFilesTableOrderingComposer,
          $$AgentKnowledgeFilesTableAnnotationComposer,
          $$AgentKnowledgeFilesTableCreateCompanionBuilder,
          $$AgentKnowledgeFilesTableUpdateCompanionBuilder,
          (
            AgentKnowledgeFileRow,
            BaseReferences<
              _$AppDatabase,
              $AgentKnowledgeFilesTable,
              AgentKnowledgeFileRow
            >,
          ),
          AgentKnowledgeFileRow,
          PrefetchHooks Function()
        > {
  $$AgentKnowledgeFilesTableTableManager(
    _$AppDatabase db,
    $AgentKnowledgeFilesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AgentKnowledgeFilesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AgentKnowledgeFilesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$AgentKnowledgeFilesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> agentId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> sourceType = const Value.absent(),
                Value<String> sizeLabel = const Value.absent(),
                Value<bool> indexed = const Value.absent(),
                Value<String> filePath = const Value.absent(),
                Value<String> contentExcerpt = const Value.absent(),
                Value<String?> indexError = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentKnowledgeFilesCompanion(
                id: id,
                agentId: agentId,
                name: name,
                sourceType: sourceType,
                sizeLabel: sizeLabel,
                indexed: indexed,
                filePath: filePath,
                contentExcerpt: contentExcerpt,
                indexError: indexError,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String agentId,
                required String name,
                required String sourceType,
                required String sizeLabel,
                Value<bool> indexed = const Value.absent(),
                Value<String> filePath = const Value.absent(),
                Value<String> contentExcerpt = const Value.absent(),
                Value<String?> indexError = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentKnowledgeFilesCompanion.insert(
                id: id,
                agentId: agentId,
                name: name,
                sourceType: sourceType,
                sizeLabel: sizeLabel,
                indexed: indexed,
                filePath: filePath,
                contentExcerpt: contentExcerpt,
                indexError: indexError,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AgentKnowledgeFilesTable, AgentKnowledgeFileRow>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $AgentKnowledgeFilesTable,
                    AgentKnowledgeFileRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AgentKnowledgeFilesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AgentKnowledgeFilesTable,
      AgentKnowledgeFileRow,
      $$AgentKnowledgeFilesTableFilterComposer,
      $$AgentKnowledgeFilesTableOrderingComposer,
      $$AgentKnowledgeFilesTableAnnotationComposer,
      $$AgentKnowledgeFilesTableCreateCompanionBuilder,
      $$AgentKnowledgeFilesTableUpdateCompanionBuilder,
      (
        AgentKnowledgeFileRow,
        BaseReferences<
          _$AppDatabase,
          $AgentKnowledgeFilesTable,
          AgentKnowledgeFileRow
        >,
      ),
      AgentKnowledgeFileRow,
      PrefetchHooks Function()
    >;
typedef $$AgentExecutionLogsTableCreateCompanionBuilder =
    AgentExecutionLogsCompanion Function({
      required String id,
      required String agentId,
      required String workspaceId,
      required String executionType,
      required String status,
      required String summary,
      Value<String?> modelRef,
      Value<String?> toolRef,
      Value<String?> peerAgentId,
      Value<String?> errorDetail,
      Value<String> eventsJson,
      required int startedAt,
      Value<int?> completedAt,
      Value<int?> durationMs,
      Value<int> rowid,
    });
typedef $$AgentExecutionLogsTableUpdateCompanionBuilder =
    AgentExecutionLogsCompanion Function({
      Value<String> id,
      Value<String> agentId,
      Value<String> workspaceId,
      Value<String> executionType,
      Value<String> status,
      Value<String> summary,
      Value<String?> modelRef,
      Value<String?> toolRef,
      Value<String?> peerAgentId,
      Value<String?> errorDetail,
      Value<String> eventsJson,
      Value<int> startedAt,
      Value<int?> completedAt,
      Value<int?> durationMs,
      Value<int> rowid,
    });

class $$AgentExecutionLogsTableFilterComposer
    extends Composer<_$AppDatabase, $AgentExecutionLogsTable> {
  $$AgentExecutionLogsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get executionType => $composableBuilder(
    column: $table.executionType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get modelRef => $composableBuilder(
    column: $table.modelRef,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get toolRef => $composableBuilder(
    column: $table.toolRef,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get peerAgentId => $composableBuilder(
    column: $table.peerAgentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get errorDetail => $composableBuilder(
    column: $table.errorDetail,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get eventsJson => $composableBuilder(
    column: $table.eventsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get startedAt => $composableBuilder(
    column: $table.startedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AgentExecutionLogsTableOrderingComposer
    extends Composer<_$AppDatabase, $AgentExecutionLogsTable> {
  $$AgentExecutionLogsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get executionType => $composableBuilder(
    column: $table.executionType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get summary => $composableBuilder(
    column: $table.summary,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modelRef => $composableBuilder(
    column: $table.modelRef,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get toolRef => $composableBuilder(
    column: $table.toolRef,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get peerAgentId => $composableBuilder(
    column: $table.peerAgentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get errorDetail => $composableBuilder(
    column: $table.errorDetail,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get eventsJson => $composableBuilder(
    column: $table.eventsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get startedAt => $composableBuilder(
    column: $table.startedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AgentExecutionLogsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AgentExecutionLogsTable> {
  $$AgentExecutionLogsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get agentId =>
      $composableBuilder(column: $table.agentId, builder: (column) => column);

  GeneratedColumn<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get executionType => $composableBuilder(
    column: $table.executionType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get summary =>
      $composableBuilder(column: $table.summary, builder: (column) => column);

  GeneratedColumn<String> get modelRef =>
      $composableBuilder(column: $table.modelRef, builder: (column) => column);

  GeneratedColumn<String> get toolRef =>
      $composableBuilder(column: $table.toolRef, builder: (column) => column);

  GeneratedColumn<String> get peerAgentId => $composableBuilder(
    column: $table.peerAgentId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get errorDetail => $composableBuilder(
    column: $table.errorDetail,
    builder: (column) => column,
  );

  GeneratedColumn<String> get eventsJson => $composableBuilder(
    column: $table.eventsJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get startedAt =>
      $composableBuilder(column: $table.startedAt, builder: (column) => column);

  GeneratedColumn<int> get completedAt => $composableBuilder(
    column: $table.completedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => column,
  );
}

class $$AgentExecutionLogsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AgentExecutionLogsTable,
          AgentExecutionLogRow,
          $$AgentExecutionLogsTableFilterComposer,
          $$AgentExecutionLogsTableOrderingComposer,
          $$AgentExecutionLogsTableAnnotationComposer,
          $$AgentExecutionLogsTableCreateCompanionBuilder,
          $$AgentExecutionLogsTableUpdateCompanionBuilder,
          (
            AgentExecutionLogRow,
            BaseReferences<
              _$AppDatabase,
              $AgentExecutionLogsTable,
              AgentExecutionLogRow
            >,
          ),
          AgentExecutionLogRow,
          PrefetchHooks Function()
        > {
  $$AgentExecutionLogsTableTableManager(
    _$AppDatabase db,
    $AgentExecutionLogsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AgentExecutionLogsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AgentExecutionLogsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AgentExecutionLogsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> agentId = const Value.absent(),
                Value<String> workspaceId = const Value.absent(),
                Value<String> executionType = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String> summary = const Value.absent(),
                Value<String?> modelRef = const Value.absent(),
                Value<String?> toolRef = const Value.absent(),
                Value<String?> peerAgentId = const Value.absent(),
                Value<String?> errorDetail = const Value.absent(),
                Value<String> eventsJson = const Value.absent(),
                Value<int> startedAt = const Value.absent(),
                Value<int?> completedAt = const Value.absent(),
                Value<int?> durationMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentExecutionLogsCompanion(
                id: id,
                agentId: agentId,
                workspaceId: workspaceId,
                executionType: executionType,
                status: status,
                summary: summary,
                modelRef: modelRef,
                toolRef: toolRef,
                peerAgentId: peerAgentId,
                errorDetail: errorDetail,
                eventsJson: eventsJson,
                startedAt: startedAt,
                completedAt: completedAt,
                durationMs: durationMs,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String agentId,
                required String workspaceId,
                required String executionType,
                required String status,
                required String summary,
                Value<String?> modelRef = const Value.absent(),
                Value<String?> toolRef = const Value.absent(),
                Value<String?> peerAgentId = const Value.absent(),
                Value<String?> errorDetail = const Value.absent(),
                Value<String> eventsJson = const Value.absent(),
                required int startedAt,
                Value<int?> completedAt = const Value.absent(),
                Value<int?> durationMs = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentExecutionLogsCompanion.insert(
                id: id,
                agentId: agentId,
                workspaceId: workspaceId,
                executionType: executionType,
                status: status,
                summary: summary,
                modelRef: modelRef,
                toolRef: toolRef,
                peerAgentId: peerAgentId,
                errorDetail: errorDetail,
                eventsJson: eventsJson,
                startedAt: startedAt,
                completedAt: completedAt,
                durationMs: durationMs,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AgentExecutionLogsTable, AgentExecutionLogRow>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $AgentExecutionLogsTable,
                    AgentExecutionLogRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AgentExecutionLogsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AgentExecutionLogsTable,
      AgentExecutionLogRow,
      $$AgentExecutionLogsTableFilterComposer,
      $$AgentExecutionLogsTableOrderingComposer,
      $$AgentExecutionLogsTableAnnotationComposer,
      $$AgentExecutionLogsTableCreateCompanionBuilder,
      $$AgentExecutionLogsTableUpdateCompanionBuilder,
      (
        AgentExecutionLogRow,
        BaseReferences<
          _$AppDatabase,
          $AgentExecutionLogsTable,
          AgentExecutionLogRow
        >,
      ),
      AgentExecutionLogRow,
      PrefetchHooks Function()
    >;
typedef $$StudioPrefsTableCreateCompanionBuilder =
    StudioPrefsCompanion Function({
      required String workspaceId,
      required String prefKey,
      required String prefValue,
      Value<int> rowid,
    });
typedef $$StudioPrefsTableUpdateCompanionBuilder =
    StudioPrefsCompanion Function({
      Value<String> workspaceId,
      Value<String> prefKey,
      Value<String> prefValue,
      Value<int> rowid,
    });

class $$StudioPrefsTableFilterComposer
    extends Composer<_$AppDatabase, $StudioPrefsTable> {
  $$StudioPrefsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get prefKey => $composableBuilder(
    column: $table.prefKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get prefValue => $composableBuilder(
    column: $table.prefValue,
    builder: (column) => ColumnFilters(column),
  );
}

class $$StudioPrefsTableOrderingComposer
    extends Composer<_$AppDatabase, $StudioPrefsTable> {
  $$StudioPrefsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get prefKey => $composableBuilder(
    column: $table.prefKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get prefValue => $composableBuilder(
    column: $table.prefValue,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$StudioPrefsTableAnnotationComposer
    extends Composer<_$AppDatabase, $StudioPrefsTable> {
  $$StudioPrefsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get prefKey =>
      $composableBuilder(column: $table.prefKey, builder: (column) => column);

  GeneratedColumn<String> get prefValue =>
      $composableBuilder(column: $table.prefValue, builder: (column) => column);
}

class $$StudioPrefsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $StudioPrefsTable,
          StudioPrefRow,
          $$StudioPrefsTableFilterComposer,
          $$StudioPrefsTableOrderingComposer,
          $$StudioPrefsTableAnnotationComposer,
          $$StudioPrefsTableCreateCompanionBuilder,
          $$StudioPrefsTableUpdateCompanionBuilder,
          (
            StudioPrefRow,
            BaseReferences<_$AppDatabase, $StudioPrefsTable, StudioPrefRow>,
          ),
          StudioPrefRow,
          PrefetchHooks Function()
        > {
  $$StudioPrefsTableTableManager(_$AppDatabase db, $StudioPrefsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StudioPrefsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StudioPrefsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StudioPrefsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> workspaceId = const Value.absent(),
                Value<String> prefKey = const Value.absent(),
                Value<String> prefValue = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => StudioPrefsCompanion(
                workspaceId: workspaceId,
                prefKey: prefKey,
                prefValue: prefValue,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String workspaceId,
                required String prefKey,
                required String prefValue,
                Value<int> rowid = const Value.absent(),
              }) => StudioPrefsCompanion.insert(
                workspaceId: workspaceId,
                prefKey: prefKey,
                prefValue: prefValue,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$StudioPrefsTable, StudioPrefRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $StudioPrefsTable,
                    StudioPrefRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$StudioPrefsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $StudioPrefsTable,
      StudioPrefRow,
      $$StudioPrefsTableFilterComposer,
      $$StudioPrefsTableOrderingComposer,
      $$StudioPrefsTableAnnotationComposer,
      $$StudioPrefsTableCreateCompanionBuilder,
      $$StudioPrefsTableUpdateCompanionBuilder,
      (
        StudioPrefRow,
        BaseReferences<_$AppDatabase, $StudioPrefsTable, StudioPrefRow>,
      ),
      StudioPrefRow,
      PrefetchHooks Function()
    >;
typedef $$ProviderConnectionsTableCreateCompanionBuilder =
    ProviderConnectionsCompanion Function({
      required String id,
      required String workspaceId,
      required String kind,
      required String name,
      required String endpointUrl,
      Value<String> apiKey,
      Value<String?> requestTemplate,
      Value<String> templateConfigJson,
      Value<bool> isConnected,
      Value<int?> lastVerifiedAt,
      Value<String?> lastError,
      Value<int> rowid,
    });
typedef $$ProviderConnectionsTableUpdateCompanionBuilder =
    ProviderConnectionsCompanion Function({
      Value<String> id,
      Value<String> workspaceId,
      Value<String> kind,
      Value<String> name,
      Value<String> endpointUrl,
      Value<String> apiKey,
      Value<String?> requestTemplate,
      Value<String> templateConfigJson,
      Value<bool> isConnected,
      Value<int?> lastVerifiedAt,
      Value<String?> lastError,
      Value<int> rowid,
    });

class $$ProviderConnectionsTableFilterComposer
    extends Composer<_$AppDatabase, $ProviderConnectionsTable> {
  $$ProviderConnectionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get endpointUrl => $composableBuilder(
    column: $table.endpointUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get apiKey => $composableBuilder(
    column: $table.apiKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get requestTemplate => $composableBuilder(
    column: $table.requestTemplate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get templateConfigJson => $composableBuilder(
    column: $table.templateConfigJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isConnected => $composableBuilder(
    column: $table.isConnected,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastVerifiedAt => $composableBuilder(
    column: $table.lastVerifiedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ProviderConnectionsTableOrderingComposer
    extends Composer<_$AppDatabase, $ProviderConnectionsTable> {
  $$ProviderConnectionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get endpointUrl => $composableBuilder(
    column: $table.endpointUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get apiKey => $composableBuilder(
    column: $table.apiKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get requestTemplate => $composableBuilder(
    column: $table.requestTemplate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get templateConfigJson => $composableBuilder(
    column: $table.templateConfigJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isConnected => $composableBuilder(
    column: $table.isConnected,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastVerifiedAt => $composableBuilder(
    column: $table.lastVerifiedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ProviderConnectionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ProviderConnectionsTable> {
  $$ProviderConnectionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get endpointUrl => $composableBuilder(
    column: $table.endpointUrl,
    builder: (column) => column,
  );

  GeneratedColumn<String> get apiKey =>
      $composableBuilder(column: $table.apiKey, builder: (column) => column);

  GeneratedColumn<String> get requestTemplate => $composableBuilder(
    column: $table.requestTemplate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get templateConfigJson => $composableBuilder(
    column: $table.templateConfigJson,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isConnected => $composableBuilder(
    column: $table.isConnected,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastVerifiedAt => $composableBuilder(
    column: $table.lastVerifiedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastError =>
      $composableBuilder(column: $table.lastError, builder: (column) => column);
}

class $$ProviderConnectionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ProviderConnectionsTable,
          ProviderConnectionRow,
          $$ProviderConnectionsTableFilterComposer,
          $$ProviderConnectionsTableOrderingComposer,
          $$ProviderConnectionsTableAnnotationComposer,
          $$ProviderConnectionsTableCreateCompanionBuilder,
          $$ProviderConnectionsTableUpdateCompanionBuilder,
          (
            ProviderConnectionRow,
            BaseReferences<
              _$AppDatabase,
              $ProviderConnectionsTable,
              ProviderConnectionRow
            >,
          ),
          ProviderConnectionRow,
          PrefetchHooks Function()
        > {
  $$ProviderConnectionsTableTableManager(
    _$AppDatabase db,
    $ProviderConnectionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ProviderConnectionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ProviderConnectionsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ProviderConnectionsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> workspaceId = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> endpointUrl = const Value.absent(),
                Value<String> apiKey = const Value.absent(),
                Value<String?> requestTemplate = const Value.absent(),
                Value<String> templateConfigJson = const Value.absent(),
                Value<bool> isConnected = const Value.absent(),
                Value<int?> lastVerifiedAt = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProviderConnectionsCompanion(
                id: id,
                workspaceId: workspaceId,
                kind: kind,
                name: name,
                endpointUrl: endpointUrl,
                apiKey: apiKey,
                requestTemplate: requestTemplate,
                templateConfigJson: templateConfigJson,
                isConnected: isConnected,
                lastVerifiedAt: lastVerifiedAt,
                lastError: lastError,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String workspaceId,
                required String kind,
                required String name,
                required String endpointUrl,
                Value<String> apiKey = const Value.absent(),
                Value<String?> requestTemplate = const Value.absent(),
                Value<String> templateConfigJson = const Value.absent(),
                Value<bool> isConnected = const Value.absent(),
                Value<int?> lastVerifiedAt = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ProviderConnectionsCompanion.insert(
                id: id,
                workspaceId: workspaceId,
                kind: kind,
                name: name,
                endpointUrl: endpointUrl,
                apiKey: apiKey,
                requestTemplate: requestTemplate,
                templateConfigJson: templateConfigJson,
                isConnected: isConnected,
                lastVerifiedAt: lastVerifiedAt,
                lastError: lastError,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ProviderConnectionsTable, ProviderConnectionRow>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $ProviderConnectionsTable,
                    ProviderConnectionRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ProviderConnectionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ProviderConnectionsTable,
      ProviderConnectionRow,
      $$ProviderConnectionsTableFilterComposer,
      $$ProviderConnectionsTableOrderingComposer,
      $$ProviderConnectionsTableAnnotationComposer,
      $$ProviderConnectionsTableCreateCompanionBuilder,
      $$ProviderConnectionsTableUpdateCompanionBuilder,
      (
        ProviderConnectionRow,
        BaseReferences<
          _$AppDatabase,
          $ProviderConnectionsTable,
          ProviderConnectionRow
        >,
      ),
      ProviderConnectionRow,
      PrefetchHooks Function()
    >;
typedef $$WorkspaceModelsTableCreateCompanionBuilder =
    WorkspaceModelsCompanion Function({
      required String id,
      required String workspaceId,
      required String name,
      required String modelIdentifier,
      Value<String> variant,
      required String category,
      required String source,
      required String format,
      Value<String> quantization,
      Value<String?> providerConnectionId,
      Value<String> sourceRepo,
      Value<String> revision,
      Value<String> architecture,
      Value<String> parameterCount,
      Value<String> license,
      Value<String> localPath,
      Value<String> manifestJson,
      Value<String> validationStatus,
      Value<String> validationNotes,
      Value<String> inferenceStatus,
      Value<String> inferenceNotes,
      Value<String> capabilitiesJson,
      Value<bool> metadataVerified,
      Value<int?> sizeBytes,
      Value<String> checksumSha256,
      required int createdAt,
      Value<int> rowid,
    });
typedef $$WorkspaceModelsTableUpdateCompanionBuilder =
    WorkspaceModelsCompanion Function({
      Value<String> id,
      Value<String> workspaceId,
      Value<String> name,
      Value<String> modelIdentifier,
      Value<String> variant,
      Value<String> category,
      Value<String> source,
      Value<String> format,
      Value<String> quantization,
      Value<String?> providerConnectionId,
      Value<String> sourceRepo,
      Value<String> revision,
      Value<String> architecture,
      Value<String> parameterCount,
      Value<String> license,
      Value<String> localPath,
      Value<String> manifestJson,
      Value<String> validationStatus,
      Value<String> validationNotes,
      Value<String> inferenceStatus,
      Value<String> inferenceNotes,
      Value<String> capabilitiesJson,
      Value<bool> metadataVerified,
      Value<int?> sizeBytes,
      Value<String> checksumSha256,
      Value<int> createdAt,
      Value<int> rowid,
    });

class $$WorkspaceModelsTableFilterComposer
    extends Composer<_$AppDatabase, $WorkspaceModelsTable> {
  $$WorkspaceModelsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get modelIdentifier => $composableBuilder(
    column: $table.modelIdentifier,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get variant => $composableBuilder(
    column: $table.variant,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get format => $composableBuilder(
    column: $table.format,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get quantization => $composableBuilder(
    column: $table.quantization,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get providerConnectionId => $composableBuilder(
    column: $table.providerConnectionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceRepo => $composableBuilder(
    column: $table.sourceRepo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get architecture => $composableBuilder(
    column: $table.architecture,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get parameterCount => $composableBuilder(
    column: $table.parameterCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get license => $composableBuilder(
    column: $table.license,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get localPath => $composableBuilder(
    column: $table.localPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get manifestJson => $composableBuilder(
    column: $table.manifestJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get validationStatus => $composableBuilder(
    column: $table.validationStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get validationNotes => $composableBuilder(
    column: $table.validationNotes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get inferenceStatus => $composableBuilder(
    column: $table.inferenceStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get inferenceNotes => $composableBuilder(
    column: $table.inferenceNotes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get capabilitiesJson => $composableBuilder(
    column: $table.capabilitiesJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get metadataVerified => $composableBuilder(
    column: $table.metadataVerified,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sizeBytes => $composableBuilder(
    column: $table.sizeBytes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get checksumSha256 => $composableBuilder(
    column: $table.checksumSha256,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$WorkspaceModelsTableOrderingComposer
    extends Composer<_$AppDatabase, $WorkspaceModelsTable> {
  $$WorkspaceModelsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modelIdentifier => $composableBuilder(
    column: $table.modelIdentifier,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get variant => $composableBuilder(
    column: $table.variant,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get format => $composableBuilder(
    column: $table.format,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get quantization => $composableBuilder(
    column: $table.quantization,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get providerConnectionId => $composableBuilder(
    column: $table.providerConnectionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceRepo => $composableBuilder(
    column: $table.sourceRepo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get architecture => $composableBuilder(
    column: $table.architecture,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get parameterCount => $composableBuilder(
    column: $table.parameterCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get license => $composableBuilder(
    column: $table.license,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get localPath => $composableBuilder(
    column: $table.localPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get manifestJson => $composableBuilder(
    column: $table.manifestJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get validationStatus => $composableBuilder(
    column: $table.validationStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get validationNotes => $composableBuilder(
    column: $table.validationNotes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get inferenceStatus => $composableBuilder(
    column: $table.inferenceStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get inferenceNotes => $composableBuilder(
    column: $table.inferenceNotes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get capabilitiesJson => $composableBuilder(
    column: $table.capabilitiesJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get metadataVerified => $composableBuilder(
    column: $table.metadataVerified,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sizeBytes => $composableBuilder(
    column: $table.sizeBytes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get checksumSha256 => $composableBuilder(
    column: $table.checksumSha256,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$WorkspaceModelsTableAnnotationComposer
    extends Composer<_$AppDatabase, $WorkspaceModelsTable> {
  $$WorkspaceModelsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get modelIdentifier => $composableBuilder(
    column: $table.modelIdentifier,
    builder: (column) => column,
  );

  GeneratedColumn<String> get variant =>
      $composableBuilder(column: $table.variant, builder: (column) => column);

  GeneratedColumn<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get format =>
      $composableBuilder(column: $table.format, builder: (column) => column);

  GeneratedColumn<String> get quantization => $composableBuilder(
    column: $table.quantization,
    builder: (column) => column,
  );

  GeneratedColumn<String> get providerConnectionId => $composableBuilder(
    column: $table.providerConnectionId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sourceRepo => $composableBuilder(
    column: $table.sourceRepo,
    builder: (column) => column,
  );

  GeneratedColumn<String> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);

  GeneratedColumn<String> get architecture => $composableBuilder(
    column: $table.architecture,
    builder: (column) => column,
  );

  GeneratedColumn<String> get parameterCount => $composableBuilder(
    column: $table.parameterCount,
    builder: (column) => column,
  );

  GeneratedColumn<String> get license =>
      $composableBuilder(column: $table.license, builder: (column) => column);

  GeneratedColumn<String> get localPath =>
      $composableBuilder(column: $table.localPath, builder: (column) => column);

  GeneratedColumn<String> get manifestJson => $composableBuilder(
    column: $table.manifestJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get validationStatus => $composableBuilder(
    column: $table.validationStatus,
    builder: (column) => column,
  );

  GeneratedColumn<String> get validationNotes => $composableBuilder(
    column: $table.validationNotes,
    builder: (column) => column,
  );

  GeneratedColumn<String> get inferenceStatus => $composableBuilder(
    column: $table.inferenceStatus,
    builder: (column) => column,
  );

  GeneratedColumn<String> get inferenceNotes => $composableBuilder(
    column: $table.inferenceNotes,
    builder: (column) => column,
  );

  GeneratedColumn<String> get capabilitiesJson => $composableBuilder(
    column: $table.capabilitiesJson,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get metadataVerified => $composableBuilder(
    column: $table.metadataVerified,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sizeBytes =>
      $composableBuilder(column: $table.sizeBytes, builder: (column) => column);

  GeneratedColumn<String> get checksumSha256 => $composableBuilder(
    column: $table.checksumSha256,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$WorkspaceModelsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $WorkspaceModelsTable,
          WorkspaceModelRow,
          $$WorkspaceModelsTableFilterComposer,
          $$WorkspaceModelsTableOrderingComposer,
          $$WorkspaceModelsTableAnnotationComposer,
          $$WorkspaceModelsTableCreateCompanionBuilder,
          $$WorkspaceModelsTableUpdateCompanionBuilder,
          (
            WorkspaceModelRow,
            BaseReferences<
              _$AppDatabase,
              $WorkspaceModelsTable,
              WorkspaceModelRow
            >,
          ),
          WorkspaceModelRow,
          PrefetchHooks Function()
        > {
  $$WorkspaceModelsTableTableManager(
    _$AppDatabase db,
    $WorkspaceModelsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$WorkspaceModelsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$WorkspaceModelsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$WorkspaceModelsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> workspaceId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> modelIdentifier = const Value.absent(),
                Value<String> variant = const Value.absent(),
                Value<String> category = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String> format = const Value.absent(),
                Value<String> quantization = const Value.absent(),
                Value<String?> providerConnectionId = const Value.absent(),
                Value<String> sourceRepo = const Value.absent(),
                Value<String> revision = const Value.absent(),
                Value<String> architecture = const Value.absent(),
                Value<String> parameterCount = const Value.absent(),
                Value<String> license = const Value.absent(),
                Value<String> localPath = const Value.absent(),
                Value<String> manifestJson = const Value.absent(),
                Value<String> validationStatus = const Value.absent(),
                Value<String> validationNotes = const Value.absent(),
                Value<String> inferenceStatus = const Value.absent(),
                Value<String> inferenceNotes = const Value.absent(),
                Value<String> capabilitiesJson = const Value.absent(),
                Value<bool> metadataVerified = const Value.absent(),
                Value<int?> sizeBytes = const Value.absent(),
                Value<String> checksumSha256 = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WorkspaceModelsCompanion(
                id: id,
                workspaceId: workspaceId,
                name: name,
                modelIdentifier: modelIdentifier,
                variant: variant,
                category: category,
                source: source,
                format: format,
                quantization: quantization,
                providerConnectionId: providerConnectionId,
                sourceRepo: sourceRepo,
                revision: revision,
                architecture: architecture,
                parameterCount: parameterCount,
                license: license,
                localPath: localPath,
                manifestJson: manifestJson,
                validationStatus: validationStatus,
                validationNotes: validationNotes,
                inferenceStatus: inferenceStatus,
                inferenceNotes: inferenceNotes,
                capabilitiesJson: capabilitiesJson,
                metadataVerified: metadataVerified,
                sizeBytes: sizeBytes,
                checksumSha256: checksumSha256,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String workspaceId,
                required String name,
                required String modelIdentifier,
                Value<String> variant = const Value.absent(),
                required String category,
                required String source,
                required String format,
                Value<String> quantization = const Value.absent(),
                Value<String?> providerConnectionId = const Value.absent(),
                Value<String> sourceRepo = const Value.absent(),
                Value<String> revision = const Value.absent(),
                Value<String> architecture = const Value.absent(),
                Value<String> parameterCount = const Value.absent(),
                Value<String> license = const Value.absent(),
                Value<String> localPath = const Value.absent(),
                Value<String> manifestJson = const Value.absent(),
                Value<String> validationStatus = const Value.absent(),
                Value<String> validationNotes = const Value.absent(),
                Value<String> inferenceStatus = const Value.absent(),
                Value<String> inferenceNotes = const Value.absent(),
                Value<String> capabilitiesJson = const Value.absent(),
                Value<bool> metadataVerified = const Value.absent(),
                Value<int?> sizeBytes = const Value.absent(),
                Value<String> checksumSha256 = const Value.absent(),
                required int createdAt,
                Value<int> rowid = const Value.absent(),
              }) => WorkspaceModelsCompanion.insert(
                id: id,
                workspaceId: workspaceId,
                name: name,
                modelIdentifier: modelIdentifier,
                variant: variant,
                category: category,
                source: source,
                format: format,
                quantization: quantization,
                providerConnectionId: providerConnectionId,
                sourceRepo: sourceRepo,
                revision: revision,
                architecture: architecture,
                parameterCount: parameterCount,
                license: license,
                localPath: localPath,
                manifestJson: manifestJson,
                validationStatus: validationStatus,
                validationNotes: validationNotes,
                inferenceStatus: inferenceStatus,
                inferenceNotes: inferenceNotes,
                capabilitiesJson: capabilitiesJson,
                metadataVerified: metadataVerified,
                sizeBytes: sizeBytes,
                checksumSha256: checksumSha256,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$WorkspaceModelsTable, WorkspaceModelRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $WorkspaceModelsTable,
                    WorkspaceModelRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$WorkspaceModelsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $WorkspaceModelsTable,
      WorkspaceModelRow,
      $$WorkspaceModelsTableFilterComposer,
      $$WorkspaceModelsTableOrderingComposer,
      $$WorkspaceModelsTableAnnotationComposer,
      $$WorkspaceModelsTableCreateCompanionBuilder,
      $$WorkspaceModelsTableUpdateCompanionBuilder,
      (
        WorkspaceModelRow,
        BaseReferences<_$AppDatabase, $WorkspaceModelsTable, WorkspaceModelRow>,
      ),
      WorkspaceModelRow,
      PrefetchHooks Function()
    >;
typedef $$ModelPlaygroundConversationsTableCreateCompanionBuilder =
    ModelPlaygroundConversationsCompanion Function({
      required String id,
      required String workspaceId,
      required String modelId,
      required String title,
      Value<String> systemPrompt,
      Value<double> temperature,
      Value<double> topP,
      Value<int> maxTokens,
      Value<String> reasoningEffort,
      Value<String> mode,
      required int updatedAt,
      Value<int> rowid,
    });
typedef $$ModelPlaygroundConversationsTableUpdateCompanionBuilder =
    ModelPlaygroundConversationsCompanion Function({
      Value<String> id,
      Value<String> workspaceId,
      Value<String> modelId,
      Value<String> title,
      Value<String> systemPrompt,
      Value<double> temperature,
      Value<double> topP,
      Value<int> maxTokens,
      Value<String> reasoningEffort,
      Value<String> mode,
      Value<int> updatedAt,
      Value<int> rowid,
    });

class $$ModelPlaygroundConversationsTableFilterComposer
    extends Composer<_$AppDatabase, $ModelPlaygroundConversationsTable> {
  $$ModelPlaygroundConversationsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get modelId => $composableBuilder(
    column: $table.modelId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get systemPrompt => $composableBuilder(
    column: $table.systemPrompt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get temperature => $composableBuilder(
    column: $table.temperature,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get topP => $composableBuilder(
    column: $table.topP,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get maxTokens => $composableBuilder(
    column: $table.maxTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reasoningEffort => $composableBuilder(
    column: $table.reasoningEffort,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mode => $composableBuilder(
    column: $table.mode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ModelPlaygroundConversationsTableOrderingComposer
    extends Composer<_$AppDatabase, $ModelPlaygroundConversationsTable> {
  $$ModelPlaygroundConversationsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modelId => $composableBuilder(
    column: $table.modelId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get systemPrompt => $composableBuilder(
    column: $table.systemPrompt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get temperature => $composableBuilder(
    column: $table.temperature,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get topP => $composableBuilder(
    column: $table.topP,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get maxTokens => $composableBuilder(
    column: $table.maxTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reasoningEffort => $composableBuilder(
    column: $table.reasoningEffort,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mode => $composableBuilder(
    column: $table.mode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ModelPlaygroundConversationsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ModelPlaygroundConversationsTable> {
  $$ModelPlaygroundConversationsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get modelId =>
      $composableBuilder(column: $table.modelId, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get systemPrompt => $composableBuilder(
    column: $table.systemPrompt,
    builder: (column) => column,
  );

  GeneratedColumn<double> get temperature => $composableBuilder(
    column: $table.temperature,
    builder: (column) => column,
  );

  GeneratedColumn<double> get topP =>
      $composableBuilder(column: $table.topP, builder: (column) => column);

  GeneratedColumn<int> get maxTokens =>
      $composableBuilder(column: $table.maxTokens, builder: (column) => column);

  GeneratedColumn<String> get reasoningEffort => $composableBuilder(
    column: $table.reasoningEffort,
    builder: (column) => column,
  );

  GeneratedColumn<String> get mode =>
      $composableBuilder(column: $table.mode, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$ModelPlaygroundConversationsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ModelPlaygroundConversationsTable,
          ModelPlaygroundConvRow,
          $$ModelPlaygroundConversationsTableFilterComposer,
          $$ModelPlaygroundConversationsTableOrderingComposer,
          $$ModelPlaygroundConversationsTableAnnotationComposer,
          $$ModelPlaygroundConversationsTableCreateCompanionBuilder,
          $$ModelPlaygroundConversationsTableUpdateCompanionBuilder,
          (
            ModelPlaygroundConvRow,
            BaseReferences<
              _$AppDatabase,
              $ModelPlaygroundConversationsTable,
              ModelPlaygroundConvRow
            >,
          ),
          ModelPlaygroundConvRow,
          PrefetchHooks Function()
        > {
  $$ModelPlaygroundConversationsTableTableManager(
    _$AppDatabase db,
    $ModelPlaygroundConversationsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ModelPlaygroundConversationsTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$ModelPlaygroundConversationsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ModelPlaygroundConversationsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> workspaceId = const Value.absent(),
                Value<String> modelId = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> systemPrompt = const Value.absent(),
                Value<double> temperature = const Value.absent(),
                Value<double> topP = const Value.absent(),
                Value<int> maxTokens = const Value.absent(),
                Value<String> reasoningEffort = const Value.absent(),
                Value<String> mode = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ModelPlaygroundConversationsCompanion(
                id: id,
                workspaceId: workspaceId,
                modelId: modelId,
                title: title,
                systemPrompt: systemPrompt,
                temperature: temperature,
                topP: topP,
                maxTokens: maxTokens,
                reasoningEffort: reasoningEffort,
                mode: mode,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String workspaceId,
                required String modelId,
                required String title,
                Value<String> systemPrompt = const Value.absent(),
                Value<double> temperature = const Value.absent(),
                Value<double> topP = const Value.absent(),
                Value<int> maxTokens = const Value.absent(),
                Value<String> reasoningEffort = const Value.absent(),
                Value<String> mode = const Value.absent(),
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ModelPlaygroundConversationsCompanion.insert(
                id: id,
                workspaceId: workspaceId,
                modelId: modelId,
                title: title,
                systemPrompt: systemPrompt,
                temperature: temperature,
                topP: topP,
                maxTokens: maxTokens,
                reasoningEffort: reasoningEffort,
                mode: mode,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $ModelPlaygroundConversationsTable,
                    ModelPlaygroundConvRow
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $ModelPlaygroundConversationsTable,
                    ModelPlaygroundConvRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ModelPlaygroundConversationsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ModelPlaygroundConversationsTable,
      ModelPlaygroundConvRow,
      $$ModelPlaygroundConversationsTableFilterComposer,
      $$ModelPlaygroundConversationsTableOrderingComposer,
      $$ModelPlaygroundConversationsTableAnnotationComposer,
      $$ModelPlaygroundConversationsTableCreateCompanionBuilder,
      $$ModelPlaygroundConversationsTableUpdateCompanionBuilder,
      (
        ModelPlaygroundConvRow,
        BaseReferences<
          _$AppDatabase,
          $ModelPlaygroundConversationsTable,
          ModelPlaygroundConvRow
        >,
      ),
      ModelPlaygroundConvRow,
      PrefetchHooks Function()
    >;
typedef $$ModelPlaygroundMessagesTableCreateCompanionBuilder =
    ModelPlaygroundMessagesCompanion Function({
      required String id,
      required String conversationId,
      required String role,
      required String content,
      Value<String> modelRef,
      Value<String> attachmentsJson,
      Value<String> reasoningText,
      Value<String> toolEventsJson,
      required int createdAt,
      Value<int> rowid,
    });
typedef $$ModelPlaygroundMessagesTableUpdateCompanionBuilder =
    ModelPlaygroundMessagesCompanion Function({
      Value<String> id,
      Value<String> conversationId,
      Value<String> role,
      Value<String> content,
      Value<String> modelRef,
      Value<String> attachmentsJson,
      Value<String> reasoningText,
      Value<String> toolEventsJson,
      Value<int> createdAt,
      Value<int> rowid,
    });

class $$ModelPlaygroundMessagesTableFilterComposer
    extends Composer<_$AppDatabase, $ModelPlaygroundMessagesTable> {
  $$ModelPlaygroundMessagesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get modelRef => $composableBuilder(
    column: $table.modelRef,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get attachmentsJson => $composableBuilder(
    column: $table.attachmentsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reasoningText => $composableBuilder(
    column: $table.reasoningText,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get toolEventsJson => $composableBuilder(
    column: $table.toolEventsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ModelPlaygroundMessagesTableOrderingComposer
    extends Composer<_$AppDatabase, $ModelPlaygroundMessagesTable> {
  $$ModelPlaygroundMessagesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modelRef => $composableBuilder(
    column: $table.modelRef,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get attachmentsJson => $composableBuilder(
    column: $table.attachmentsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reasoningText => $composableBuilder(
    column: $table.reasoningText,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get toolEventsJson => $composableBuilder(
    column: $table.toolEventsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ModelPlaygroundMessagesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ModelPlaygroundMessagesTable> {
  $$ModelPlaygroundMessagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get conversationId => $composableBuilder(
    column: $table.conversationId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get role =>
      $composableBuilder(column: $table.role, builder: (column) => column);

  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<String> get modelRef =>
      $composableBuilder(column: $table.modelRef, builder: (column) => column);

  GeneratedColumn<String> get attachmentsJson => $composableBuilder(
    column: $table.attachmentsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get reasoningText => $composableBuilder(
    column: $table.reasoningText,
    builder: (column) => column,
  );

  GeneratedColumn<String> get toolEventsJson => $composableBuilder(
    column: $table.toolEventsJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$ModelPlaygroundMessagesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ModelPlaygroundMessagesTable,
          ModelPlaygroundMsgRow,
          $$ModelPlaygroundMessagesTableFilterComposer,
          $$ModelPlaygroundMessagesTableOrderingComposer,
          $$ModelPlaygroundMessagesTableAnnotationComposer,
          $$ModelPlaygroundMessagesTableCreateCompanionBuilder,
          $$ModelPlaygroundMessagesTableUpdateCompanionBuilder,
          (
            ModelPlaygroundMsgRow,
            BaseReferences<
              _$AppDatabase,
              $ModelPlaygroundMessagesTable,
              ModelPlaygroundMsgRow
            >,
          ),
          ModelPlaygroundMsgRow,
          PrefetchHooks Function()
        > {
  $$ModelPlaygroundMessagesTableTableManager(
    _$AppDatabase db,
    $ModelPlaygroundMessagesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ModelPlaygroundMessagesTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$ModelPlaygroundMessagesTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ModelPlaygroundMessagesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> conversationId = const Value.absent(),
                Value<String> role = const Value.absent(),
                Value<String> content = const Value.absent(),
                Value<String> modelRef = const Value.absent(),
                Value<String> attachmentsJson = const Value.absent(),
                Value<String> reasoningText = const Value.absent(),
                Value<String> toolEventsJson = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ModelPlaygroundMessagesCompanion(
                id: id,
                conversationId: conversationId,
                role: role,
                content: content,
                modelRef: modelRef,
                attachmentsJson: attachmentsJson,
                reasoningText: reasoningText,
                toolEventsJson: toolEventsJson,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String conversationId,
                required String role,
                required String content,
                Value<String> modelRef = const Value.absent(),
                Value<String> attachmentsJson = const Value.absent(),
                Value<String> reasoningText = const Value.absent(),
                Value<String> toolEventsJson = const Value.absent(),
                required int createdAt,
                Value<int> rowid = const Value.absent(),
              }) => ModelPlaygroundMessagesCompanion.insert(
                id: id,
                conversationId: conversationId,
                role: role,
                content: content,
                modelRef: modelRef,
                attachmentsJson: attachmentsJson,
                reasoningText: reasoningText,
                toolEventsJson: toolEventsJson,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $ModelPlaygroundMessagesTable,
                    ModelPlaygroundMsgRow
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $ModelPlaygroundMessagesTable,
                    ModelPlaygroundMsgRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ModelPlaygroundMessagesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ModelPlaygroundMessagesTable,
      ModelPlaygroundMsgRow,
      $$ModelPlaygroundMessagesTableFilterComposer,
      $$ModelPlaygroundMessagesTableOrderingComposer,
      $$ModelPlaygroundMessagesTableAnnotationComposer,
      $$ModelPlaygroundMessagesTableCreateCompanionBuilder,
      $$ModelPlaygroundMessagesTableUpdateCompanionBuilder,
      (
        ModelPlaygroundMsgRow,
        BaseReferences<
          _$AppDatabase,
          $ModelPlaygroundMessagesTable,
          ModelPlaygroundMsgRow
        >,
      ),
      ModelPlaygroundMsgRow,
      PrefetchHooks Function()
    >;
typedef $$SpeechProviderConnectionsTableCreateCompanionBuilder =
    SpeechProviderConnectionsCompanion Function({
      required String id,
      required String workspaceId,
      required String kind,
      required String name,
      required String endpointUrl,
      Value<String> apiKey,
      Value<String> extraConfigJson,
      Value<bool> enabled,
      Value<bool> isConnected,
      Value<int?> lastVerifiedAt,
      Value<String?> lastError,
      Value<int> rowid,
    });
typedef $$SpeechProviderConnectionsTableUpdateCompanionBuilder =
    SpeechProviderConnectionsCompanion Function({
      Value<String> id,
      Value<String> workspaceId,
      Value<String> kind,
      Value<String> name,
      Value<String> endpointUrl,
      Value<String> apiKey,
      Value<String> extraConfigJson,
      Value<bool> enabled,
      Value<bool> isConnected,
      Value<int?> lastVerifiedAt,
      Value<String?> lastError,
      Value<int> rowid,
    });

class $$SpeechProviderConnectionsTableFilterComposer
    extends Composer<_$AppDatabase, $SpeechProviderConnectionsTable> {
  $$SpeechProviderConnectionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get endpointUrl => $composableBuilder(
    column: $table.endpointUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get apiKey => $composableBuilder(
    column: $table.apiKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get extraConfigJson => $composableBuilder(
    column: $table.extraConfigJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isConnected => $composableBuilder(
    column: $table.isConnected,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastVerifiedAt => $composableBuilder(
    column: $table.lastVerifiedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SpeechProviderConnectionsTableOrderingComposer
    extends Composer<_$AppDatabase, $SpeechProviderConnectionsTable> {
  $$SpeechProviderConnectionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get endpointUrl => $composableBuilder(
    column: $table.endpointUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get apiKey => $composableBuilder(
    column: $table.apiKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get extraConfigJson => $composableBuilder(
    column: $table.extraConfigJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isConnected => $composableBuilder(
    column: $table.isConnected,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastVerifiedAt => $composableBuilder(
    column: $table.lastVerifiedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SpeechProviderConnectionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SpeechProviderConnectionsTable> {
  $$SpeechProviderConnectionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get endpointUrl => $composableBuilder(
    column: $table.endpointUrl,
    builder: (column) => column,
  );

  GeneratedColumn<String> get apiKey =>
      $composableBuilder(column: $table.apiKey, builder: (column) => column);

  GeneratedColumn<String> get extraConfigJson => $composableBuilder(
    column: $table.extraConfigJson,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get enabled =>
      $composableBuilder(column: $table.enabled, builder: (column) => column);

  GeneratedColumn<bool> get isConnected => $composableBuilder(
    column: $table.isConnected,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastVerifiedAt => $composableBuilder(
    column: $table.lastVerifiedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastError =>
      $composableBuilder(column: $table.lastError, builder: (column) => column);
}

class $$SpeechProviderConnectionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SpeechProviderConnectionsTable,
          SpeechProviderConnRow,
          $$SpeechProviderConnectionsTableFilterComposer,
          $$SpeechProviderConnectionsTableOrderingComposer,
          $$SpeechProviderConnectionsTableAnnotationComposer,
          $$SpeechProviderConnectionsTableCreateCompanionBuilder,
          $$SpeechProviderConnectionsTableUpdateCompanionBuilder,
          (
            SpeechProviderConnRow,
            BaseReferences<
              _$AppDatabase,
              $SpeechProviderConnectionsTable,
              SpeechProviderConnRow
            >,
          ),
          SpeechProviderConnRow,
          PrefetchHooks Function()
        > {
  $$SpeechProviderConnectionsTableTableManager(
    _$AppDatabase db,
    $SpeechProviderConnectionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SpeechProviderConnectionsTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$SpeechProviderConnectionsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$SpeechProviderConnectionsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> workspaceId = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> endpointUrl = const Value.absent(),
                Value<String> apiKey = const Value.absent(),
                Value<String> extraConfigJson = const Value.absent(),
                Value<bool> enabled = const Value.absent(),
                Value<bool> isConnected = const Value.absent(),
                Value<int?> lastVerifiedAt = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SpeechProviderConnectionsCompanion(
                id: id,
                workspaceId: workspaceId,
                kind: kind,
                name: name,
                endpointUrl: endpointUrl,
                apiKey: apiKey,
                extraConfigJson: extraConfigJson,
                enabled: enabled,
                isConnected: isConnected,
                lastVerifiedAt: lastVerifiedAt,
                lastError: lastError,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String workspaceId,
                required String kind,
                required String name,
                required String endpointUrl,
                Value<String> apiKey = const Value.absent(),
                Value<String> extraConfigJson = const Value.absent(),
                Value<bool> enabled = const Value.absent(),
                Value<bool> isConnected = const Value.absent(),
                Value<int?> lastVerifiedAt = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SpeechProviderConnectionsCompanion.insert(
                id: id,
                workspaceId: workspaceId,
                kind: kind,
                name: name,
                endpointUrl: endpointUrl,
                apiKey: apiKey,
                extraConfigJson: extraConfigJson,
                enabled: enabled,
                isConnected: isConnected,
                lastVerifiedAt: lastVerifiedAt,
                lastError: lastError,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $SpeechProviderConnectionsTable,
                    SpeechProviderConnRow
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $SpeechProviderConnectionsTable,
                    SpeechProviderConnRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SpeechProviderConnectionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SpeechProviderConnectionsTable,
      SpeechProviderConnRow,
      $$SpeechProviderConnectionsTableFilterComposer,
      $$SpeechProviderConnectionsTableOrderingComposer,
      $$SpeechProviderConnectionsTableAnnotationComposer,
      $$SpeechProviderConnectionsTableCreateCompanionBuilder,
      $$SpeechProviderConnectionsTableUpdateCompanionBuilder,
      (
        SpeechProviderConnRow,
        BaseReferences<
          _$AppDatabase,
          $SpeechProviderConnectionsTable,
          SpeechProviderConnRow
        >,
      ),
      SpeechProviderConnRow,
      PrefetchHooks Function()
    >;
typedef $$WorkspaceSpeechSettingsTableTableCreateCompanionBuilder =
    WorkspaceSpeechSettingsTableCompanion Function({
      required String workspaceId,
      Value<String?> defaultTtsConnectionId,
      Value<String?> defaultSttConnectionId,
      Value<String> ttsVoiceId,
      Value<String> ttsLanguage,
      Value<double> ttsSpeed,
      Value<double> ttsPitch,
      Value<double> ttsVolume,
      Value<String> sttLanguage,
      Value<bool> sttAutoDetect,
      Value<String> sttMicrophoneId,
      Value<bool> autoSpeakResponses,
      Value<bool> continuousVoiceMode,
      Value<int> rowid,
    });
typedef $$WorkspaceSpeechSettingsTableTableUpdateCompanionBuilder =
    WorkspaceSpeechSettingsTableCompanion Function({
      Value<String> workspaceId,
      Value<String?> defaultTtsConnectionId,
      Value<String?> defaultSttConnectionId,
      Value<String> ttsVoiceId,
      Value<String> ttsLanguage,
      Value<double> ttsSpeed,
      Value<double> ttsPitch,
      Value<double> ttsVolume,
      Value<String> sttLanguage,
      Value<bool> sttAutoDetect,
      Value<String> sttMicrophoneId,
      Value<bool> autoSpeakResponses,
      Value<bool> continuousVoiceMode,
      Value<int> rowid,
    });

class $$WorkspaceSpeechSettingsTableTableFilterComposer
    extends Composer<_$AppDatabase, $WorkspaceSpeechSettingsTableTable> {
  $$WorkspaceSpeechSettingsTableTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get defaultTtsConnectionId => $composableBuilder(
    column: $table.defaultTtsConnectionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get defaultSttConnectionId => $composableBuilder(
    column: $table.defaultSttConnectionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ttsVoiceId => $composableBuilder(
    column: $table.ttsVoiceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ttsLanguage => $composableBuilder(
    column: $table.ttsLanguage,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get ttsSpeed => $composableBuilder(
    column: $table.ttsSpeed,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get ttsPitch => $composableBuilder(
    column: $table.ttsPitch,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get ttsVolume => $composableBuilder(
    column: $table.ttsVolume,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sttLanguage => $composableBuilder(
    column: $table.sttLanguage,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get sttAutoDetect => $composableBuilder(
    column: $table.sttAutoDetect,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sttMicrophoneId => $composableBuilder(
    column: $table.sttMicrophoneId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get autoSpeakResponses => $composableBuilder(
    column: $table.autoSpeakResponses,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get continuousVoiceMode => $composableBuilder(
    column: $table.continuousVoiceMode,
    builder: (column) => ColumnFilters(column),
  );
}

class $$WorkspaceSpeechSettingsTableTableOrderingComposer
    extends Composer<_$AppDatabase, $WorkspaceSpeechSettingsTableTable> {
  $$WorkspaceSpeechSettingsTableTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get defaultTtsConnectionId => $composableBuilder(
    column: $table.defaultTtsConnectionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get defaultSttConnectionId => $composableBuilder(
    column: $table.defaultSttConnectionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ttsVoiceId => $composableBuilder(
    column: $table.ttsVoiceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ttsLanguage => $composableBuilder(
    column: $table.ttsLanguage,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get ttsSpeed => $composableBuilder(
    column: $table.ttsSpeed,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get ttsPitch => $composableBuilder(
    column: $table.ttsPitch,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get ttsVolume => $composableBuilder(
    column: $table.ttsVolume,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sttLanguage => $composableBuilder(
    column: $table.sttLanguage,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get sttAutoDetect => $composableBuilder(
    column: $table.sttAutoDetect,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sttMicrophoneId => $composableBuilder(
    column: $table.sttMicrophoneId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get autoSpeakResponses => $composableBuilder(
    column: $table.autoSpeakResponses,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get continuousVoiceMode => $composableBuilder(
    column: $table.continuousVoiceMode,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$WorkspaceSpeechSettingsTableTableAnnotationComposer
    extends Composer<_$AppDatabase, $WorkspaceSpeechSettingsTableTable> {
  $$WorkspaceSpeechSettingsTableTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get defaultTtsConnectionId => $composableBuilder(
    column: $table.defaultTtsConnectionId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get defaultSttConnectionId => $composableBuilder(
    column: $table.defaultSttConnectionId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get ttsVoiceId => $composableBuilder(
    column: $table.ttsVoiceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get ttsLanguage => $composableBuilder(
    column: $table.ttsLanguage,
    builder: (column) => column,
  );

  GeneratedColumn<double> get ttsSpeed =>
      $composableBuilder(column: $table.ttsSpeed, builder: (column) => column);

  GeneratedColumn<double> get ttsPitch =>
      $composableBuilder(column: $table.ttsPitch, builder: (column) => column);

  GeneratedColumn<double> get ttsVolume =>
      $composableBuilder(column: $table.ttsVolume, builder: (column) => column);

  GeneratedColumn<String> get sttLanguage => $composableBuilder(
    column: $table.sttLanguage,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get sttAutoDetect => $composableBuilder(
    column: $table.sttAutoDetect,
    builder: (column) => column,
  );

  GeneratedColumn<String> get sttMicrophoneId => $composableBuilder(
    column: $table.sttMicrophoneId,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get autoSpeakResponses => $composableBuilder(
    column: $table.autoSpeakResponses,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get continuousVoiceMode => $composableBuilder(
    column: $table.continuousVoiceMode,
    builder: (column) => column,
  );
}

class $$WorkspaceSpeechSettingsTableTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $WorkspaceSpeechSettingsTableTable,
          WorkspaceSpeechSettingsRow,
          $$WorkspaceSpeechSettingsTableTableFilterComposer,
          $$WorkspaceSpeechSettingsTableTableOrderingComposer,
          $$WorkspaceSpeechSettingsTableTableAnnotationComposer,
          $$WorkspaceSpeechSettingsTableTableCreateCompanionBuilder,
          $$WorkspaceSpeechSettingsTableTableUpdateCompanionBuilder,
          (
            WorkspaceSpeechSettingsRow,
            BaseReferences<
              _$AppDatabase,
              $WorkspaceSpeechSettingsTableTable,
              WorkspaceSpeechSettingsRow
            >,
          ),
          WorkspaceSpeechSettingsRow,
          PrefetchHooks Function()
        > {
  $$WorkspaceSpeechSettingsTableTableTableManager(
    _$AppDatabase db,
    $WorkspaceSpeechSettingsTableTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$WorkspaceSpeechSettingsTableTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$WorkspaceSpeechSettingsTableTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$WorkspaceSpeechSettingsTableTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> workspaceId = const Value.absent(),
                Value<String?> defaultTtsConnectionId = const Value.absent(),
                Value<String?> defaultSttConnectionId = const Value.absent(),
                Value<String> ttsVoiceId = const Value.absent(),
                Value<String> ttsLanguage = const Value.absent(),
                Value<double> ttsSpeed = const Value.absent(),
                Value<double> ttsPitch = const Value.absent(),
                Value<double> ttsVolume = const Value.absent(),
                Value<String> sttLanguage = const Value.absent(),
                Value<bool> sttAutoDetect = const Value.absent(),
                Value<String> sttMicrophoneId = const Value.absent(),
                Value<bool> autoSpeakResponses = const Value.absent(),
                Value<bool> continuousVoiceMode = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WorkspaceSpeechSettingsTableCompanion(
                workspaceId: workspaceId,
                defaultTtsConnectionId: defaultTtsConnectionId,
                defaultSttConnectionId: defaultSttConnectionId,
                ttsVoiceId: ttsVoiceId,
                ttsLanguage: ttsLanguage,
                ttsSpeed: ttsSpeed,
                ttsPitch: ttsPitch,
                ttsVolume: ttsVolume,
                sttLanguage: sttLanguage,
                sttAutoDetect: sttAutoDetect,
                sttMicrophoneId: sttMicrophoneId,
                autoSpeakResponses: autoSpeakResponses,
                continuousVoiceMode: continuousVoiceMode,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String workspaceId,
                Value<String?> defaultTtsConnectionId = const Value.absent(),
                Value<String?> defaultSttConnectionId = const Value.absent(),
                Value<String> ttsVoiceId = const Value.absent(),
                Value<String> ttsLanguage = const Value.absent(),
                Value<double> ttsSpeed = const Value.absent(),
                Value<double> ttsPitch = const Value.absent(),
                Value<double> ttsVolume = const Value.absent(),
                Value<String> sttLanguage = const Value.absent(),
                Value<bool> sttAutoDetect = const Value.absent(),
                Value<String> sttMicrophoneId = const Value.absent(),
                Value<bool> autoSpeakResponses = const Value.absent(),
                Value<bool> continuousVoiceMode = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => WorkspaceSpeechSettingsTableCompanion.insert(
                workspaceId: workspaceId,
                defaultTtsConnectionId: defaultTtsConnectionId,
                defaultSttConnectionId: defaultSttConnectionId,
                ttsVoiceId: ttsVoiceId,
                ttsLanguage: ttsLanguage,
                ttsSpeed: ttsSpeed,
                ttsPitch: ttsPitch,
                ttsVolume: ttsVolume,
                sttLanguage: sttLanguage,
                sttAutoDetect: sttAutoDetect,
                sttMicrophoneId: sttMicrophoneId,
                autoSpeakResponses: autoSpeakResponses,
                continuousVoiceMode: continuousVoiceMode,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $WorkspaceSpeechSettingsTableTable,
                    WorkspaceSpeechSettingsRow
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $WorkspaceSpeechSettingsTableTable,
                    WorkspaceSpeechSettingsRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$WorkspaceSpeechSettingsTableTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $WorkspaceSpeechSettingsTableTable,
      WorkspaceSpeechSettingsRow,
      $$WorkspaceSpeechSettingsTableTableFilterComposer,
      $$WorkspaceSpeechSettingsTableTableOrderingComposer,
      $$WorkspaceSpeechSettingsTableTableAnnotationComposer,
      $$WorkspaceSpeechSettingsTableTableCreateCompanionBuilder,
      $$WorkspaceSpeechSettingsTableTableUpdateCompanionBuilder,
      (
        WorkspaceSpeechSettingsRow,
        BaseReferences<
          _$AppDatabase,
          $WorkspaceSpeechSettingsTableTable,
          WorkspaceSpeechSettingsRow
        >,
      ),
      WorkspaceSpeechSettingsRow,
      PrefetchHooks Function()
    >;
typedef $$GeneratedMediaItemsTableCreateCompanionBuilder =
    GeneratedMediaItemsCompanion Function({
      required String id,
      required String workspaceId,
      required String modelId,
      required String runtimeEndpoint,
      required String task,
      required String prompt,
      Value<String> negativePrompt,
      required String filePath,
      required String mimeType,
      Value<int> width,
      Value<int> height,
      Value<int> durationSeconds,
      Value<int> fps,
      Value<String> paramsJson,
      required int createdAt,
      Value<int> rowid,
    });
typedef $$GeneratedMediaItemsTableUpdateCompanionBuilder =
    GeneratedMediaItemsCompanion Function({
      Value<String> id,
      Value<String> workspaceId,
      Value<String> modelId,
      Value<String> runtimeEndpoint,
      Value<String> task,
      Value<String> prompt,
      Value<String> negativePrompt,
      Value<String> filePath,
      Value<String> mimeType,
      Value<int> width,
      Value<int> height,
      Value<int> durationSeconds,
      Value<int> fps,
      Value<String> paramsJson,
      Value<int> createdAt,
      Value<int> rowid,
    });

class $$GeneratedMediaItemsTableFilterComposer
    extends Composer<_$AppDatabase, $GeneratedMediaItemsTable> {
  $$GeneratedMediaItemsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get modelId => $composableBuilder(
    column: $table.modelId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get runtimeEndpoint => $composableBuilder(
    column: $table.runtimeEndpoint,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get task => $composableBuilder(
    column: $table.task,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get prompt => $composableBuilder(
    column: $table.prompt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get negativePrompt => $composableBuilder(
    column: $table.negativePrompt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get filePath => $composableBuilder(
    column: $table.filePath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mimeType => $composableBuilder(
    column: $table.mimeType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get width => $composableBuilder(
    column: $table.width,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get height => $composableBuilder(
    column: $table.height,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationSeconds => $composableBuilder(
    column: $table.durationSeconds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get fps => $composableBuilder(
    column: $table.fps,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get paramsJson => $composableBuilder(
    column: $table.paramsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$GeneratedMediaItemsTableOrderingComposer
    extends Composer<_$AppDatabase, $GeneratedMediaItemsTable> {
  $$GeneratedMediaItemsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modelId => $composableBuilder(
    column: $table.modelId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get runtimeEndpoint => $composableBuilder(
    column: $table.runtimeEndpoint,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get task => $composableBuilder(
    column: $table.task,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get prompt => $composableBuilder(
    column: $table.prompt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get negativePrompt => $composableBuilder(
    column: $table.negativePrompt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get filePath => $composableBuilder(
    column: $table.filePath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mimeType => $composableBuilder(
    column: $table.mimeType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get width => $composableBuilder(
    column: $table.width,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get height => $composableBuilder(
    column: $table.height,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationSeconds => $composableBuilder(
    column: $table.durationSeconds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get fps => $composableBuilder(
    column: $table.fps,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get paramsJson => $composableBuilder(
    column: $table.paramsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$GeneratedMediaItemsTableAnnotationComposer
    extends Composer<_$AppDatabase, $GeneratedMediaItemsTable> {
  $$GeneratedMediaItemsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get modelId =>
      $composableBuilder(column: $table.modelId, builder: (column) => column);

  GeneratedColumn<String> get runtimeEndpoint => $composableBuilder(
    column: $table.runtimeEndpoint,
    builder: (column) => column,
  );

  GeneratedColumn<String> get task =>
      $composableBuilder(column: $table.task, builder: (column) => column);

  GeneratedColumn<String> get prompt =>
      $composableBuilder(column: $table.prompt, builder: (column) => column);

  GeneratedColumn<String> get negativePrompt => $composableBuilder(
    column: $table.negativePrompt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get filePath =>
      $composableBuilder(column: $table.filePath, builder: (column) => column);

  GeneratedColumn<String> get mimeType =>
      $composableBuilder(column: $table.mimeType, builder: (column) => column);

  GeneratedColumn<int> get width =>
      $composableBuilder(column: $table.width, builder: (column) => column);

  GeneratedColumn<int> get height =>
      $composableBuilder(column: $table.height, builder: (column) => column);

  GeneratedColumn<int> get durationSeconds => $composableBuilder(
    column: $table.durationSeconds,
    builder: (column) => column,
  );

  GeneratedColumn<int> get fps =>
      $composableBuilder(column: $table.fps, builder: (column) => column);

  GeneratedColumn<String> get paramsJson => $composableBuilder(
    column: $table.paramsJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$GeneratedMediaItemsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $GeneratedMediaItemsTable,
          GeneratedMediaRow,
          $$GeneratedMediaItemsTableFilterComposer,
          $$GeneratedMediaItemsTableOrderingComposer,
          $$GeneratedMediaItemsTableAnnotationComposer,
          $$GeneratedMediaItemsTableCreateCompanionBuilder,
          $$GeneratedMediaItemsTableUpdateCompanionBuilder,
          (
            GeneratedMediaRow,
            BaseReferences<
              _$AppDatabase,
              $GeneratedMediaItemsTable,
              GeneratedMediaRow
            >,
          ),
          GeneratedMediaRow,
          PrefetchHooks Function()
        > {
  $$GeneratedMediaItemsTableTableManager(
    _$AppDatabase db,
    $GeneratedMediaItemsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$GeneratedMediaItemsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$GeneratedMediaItemsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$GeneratedMediaItemsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> workspaceId = const Value.absent(),
                Value<String> modelId = const Value.absent(),
                Value<String> runtimeEndpoint = const Value.absent(),
                Value<String> task = const Value.absent(),
                Value<String> prompt = const Value.absent(),
                Value<String> negativePrompt = const Value.absent(),
                Value<String> filePath = const Value.absent(),
                Value<String> mimeType = const Value.absent(),
                Value<int> width = const Value.absent(),
                Value<int> height = const Value.absent(),
                Value<int> durationSeconds = const Value.absent(),
                Value<int> fps = const Value.absent(),
                Value<String> paramsJson = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => GeneratedMediaItemsCompanion(
                id: id,
                workspaceId: workspaceId,
                modelId: modelId,
                runtimeEndpoint: runtimeEndpoint,
                task: task,
                prompt: prompt,
                negativePrompt: negativePrompt,
                filePath: filePath,
                mimeType: mimeType,
                width: width,
                height: height,
                durationSeconds: durationSeconds,
                fps: fps,
                paramsJson: paramsJson,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String workspaceId,
                required String modelId,
                required String runtimeEndpoint,
                required String task,
                required String prompt,
                Value<String> negativePrompt = const Value.absent(),
                required String filePath,
                required String mimeType,
                Value<int> width = const Value.absent(),
                Value<int> height = const Value.absent(),
                Value<int> durationSeconds = const Value.absent(),
                Value<int> fps = const Value.absent(),
                Value<String> paramsJson = const Value.absent(),
                required int createdAt,
                Value<int> rowid = const Value.absent(),
              }) => GeneratedMediaItemsCompanion.insert(
                id: id,
                workspaceId: workspaceId,
                modelId: modelId,
                runtimeEndpoint: runtimeEndpoint,
                task: task,
                prompt: prompt,
                negativePrompt: negativePrompt,
                filePath: filePath,
                mimeType: mimeType,
                width: width,
                height: height,
                durationSeconds: durationSeconds,
                fps: fps,
                paramsJson: paramsJson,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$GeneratedMediaItemsTable, GeneratedMediaRow>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $GeneratedMediaItemsTable,
                    GeneratedMediaRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$GeneratedMediaItemsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $GeneratedMediaItemsTable,
      GeneratedMediaRow,
      $$GeneratedMediaItemsTableFilterComposer,
      $$GeneratedMediaItemsTableOrderingComposer,
      $$GeneratedMediaItemsTableAnnotationComposer,
      $$GeneratedMediaItemsTableCreateCompanionBuilder,
      $$GeneratedMediaItemsTableUpdateCompanionBuilder,
      (
        GeneratedMediaRow,
        BaseReferences<
          _$AppDatabase,
          $GeneratedMediaItemsTable,
          GeneratedMediaRow
        >,
      ),
      GeneratedMediaRow,
      PrefetchHooks Function()
    >;
typedef $$AiUsageRecordsTableCreateCompanionBuilder =
    AiUsageRecordsCompanion Function({
      required String id,
      required String workspaceId,
      Value<String?> agentId,
      Value<String> agentName,
      required String taskId,
      Value<String> taskTitle,
      Value<String> taskCategory,
      Value<String?> messageId,
      required String modelId,
      required String modelName,
      required String modelIdentifier,
      required String providerId,
      required String providerName,
      required String providerKind,
      Value<bool> isLocal,
      Value<int> iterationNumber,
      Value<int> inputTokens,
      Value<int> outputTokens,
      Value<int> reasoningTokens,
      Value<int> cachedTokens,
      Value<int> imageCount,
      Value<double> audioSeconds,
      Value<double> videoSeconds,
      Value<int> toolCallsCount,
      Value<String> toolNamesJson,
      Value<double> toolCostUsd,
      Value<double> apiCostUsd,
      Value<double> totalCostUsd,
      Value<String> costSource,
      Value<String> usageSource,
      Value<String> pricingSnapshotJson,
      Value<int> durationMs,
      Value<String> status,
      Value<String?> errorMessage,
      required int createdAt,
      Value<int> rowid,
    });
typedef $$AiUsageRecordsTableUpdateCompanionBuilder =
    AiUsageRecordsCompanion Function({
      Value<String> id,
      Value<String> workspaceId,
      Value<String?> agentId,
      Value<String> agentName,
      Value<String> taskId,
      Value<String> taskTitle,
      Value<String> taskCategory,
      Value<String?> messageId,
      Value<String> modelId,
      Value<String> modelName,
      Value<String> modelIdentifier,
      Value<String> providerId,
      Value<String> providerName,
      Value<String> providerKind,
      Value<bool> isLocal,
      Value<int> iterationNumber,
      Value<int> inputTokens,
      Value<int> outputTokens,
      Value<int> reasoningTokens,
      Value<int> cachedTokens,
      Value<int> imageCount,
      Value<double> audioSeconds,
      Value<double> videoSeconds,
      Value<int> toolCallsCount,
      Value<String> toolNamesJson,
      Value<double> toolCostUsd,
      Value<double> apiCostUsd,
      Value<double> totalCostUsd,
      Value<String> costSource,
      Value<String> usageSource,
      Value<String> pricingSnapshotJson,
      Value<int> durationMs,
      Value<String> status,
      Value<String?> errorMessage,
      Value<int> createdAt,
      Value<int> rowid,
    });

class $$AiUsageRecordsTableFilterComposer
    extends Composer<_$AppDatabase, $AiUsageRecordsTable> {
  $$AiUsageRecordsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get agentName => $composableBuilder(
    column: $table.agentName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get taskId => $composableBuilder(
    column: $table.taskId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get taskTitle => $composableBuilder(
    column: $table.taskTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get taskCategory => $composableBuilder(
    column: $table.taskCategory,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get modelId => $composableBuilder(
    column: $table.modelId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get modelName => $composableBuilder(
    column: $table.modelName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get modelIdentifier => $composableBuilder(
    column: $table.modelIdentifier,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get providerId => $composableBuilder(
    column: $table.providerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get providerName => $composableBuilder(
    column: $table.providerName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get providerKind => $composableBuilder(
    column: $table.providerKind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isLocal => $composableBuilder(
    column: $table.isLocal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get iterationNumber => $composableBuilder(
    column: $table.iterationNumber,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get inputTokens => $composableBuilder(
    column: $table.inputTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get outputTokens => $composableBuilder(
    column: $table.outputTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reasoningTokens => $composableBuilder(
    column: $table.reasoningTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cachedTokens => $composableBuilder(
    column: $table.cachedTokens,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get imageCount => $composableBuilder(
    column: $table.imageCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get audioSeconds => $composableBuilder(
    column: $table.audioSeconds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get videoSeconds => $composableBuilder(
    column: $table.videoSeconds,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get toolCallsCount => $composableBuilder(
    column: $table.toolCallsCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get toolNamesJson => $composableBuilder(
    column: $table.toolNamesJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get toolCostUsd => $composableBuilder(
    column: $table.toolCostUsd,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get apiCostUsd => $composableBuilder(
    column: $table.apiCostUsd,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get totalCostUsd => $composableBuilder(
    column: $table.totalCostUsd,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get costSource => $composableBuilder(
    column: $table.costSource,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get usageSource => $composableBuilder(
    column: $table.usageSource,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pricingSnapshotJson => $composableBuilder(
    column: $table.pricingSnapshotJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get errorMessage => $composableBuilder(
    column: $table.errorMessage,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AiUsageRecordsTableOrderingComposer
    extends Composer<_$AppDatabase, $AiUsageRecordsTable> {
  $$AiUsageRecordsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get agentId => $composableBuilder(
    column: $table.agentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get agentName => $composableBuilder(
    column: $table.agentName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get taskId => $composableBuilder(
    column: $table.taskId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get taskTitle => $composableBuilder(
    column: $table.taskTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get taskCategory => $composableBuilder(
    column: $table.taskCategory,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get messageId => $composableBuilder(
    column: $table.messageId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modelId => $composableBuilder(
    column: $table.modelId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modelName => $composableBuilder(
    column: $table.modelName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modelIdentifier => $composableBuilder(
    column: $table.modelIdentifier,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get providerId => $composableBuilder(
    column: $table.providerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get providerName => $composableBuilder(
    column: $table.providerName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get providerKind => $composableBuilder(
    column: $table.providerKind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isLocal => $composableBuilder(
    column: $table.isLocal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get iterationNumber => $composableBuilder(
    column: $table.iterationNumber,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get inputTokens => $composableBuilder(
    column: $table.inputTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get outputTokens => $composableBuilder(
    column: $table.outputTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reasoningTokens => $composableBuilder(
    column: $table.reasoningTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cachedTokens => $composableBuilder(
    column: $table.cachedTokens,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get imageCount => $composableBuilder(
    column: $table.imageCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get audioSeconds => $composableBuilder(
    column: $table.audioSeconds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get videoSeconds => $composableBuilder(
    column: $table.videoSeconds,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get toolCallsCount => $composableBuilder(
    column: $table.toolCallsCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get toolNamesJson => $composableBuilder(
    column: $table.toolNamesJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get toolCostUsd => $composableBuilder(
    column: $table.toolCostUsd,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get apiCostUsd => $composableBuilder(
    column: $table.apiCostUsd,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get totalCostUsd => $composableBuilder(
    column: $table.totalCostUsd,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get costSource => $composableBuilder(
    column: $table.costSource,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get usageSource => $composableBuilder(
    column: $table.usageSource,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pricingSnapshotJson => $composableBuilder(
    column: $table.pricingSnapshotJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get errorMessage => $composableBuilder(
    column: $table.errorMessage,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AiUsageRecordsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AiUsageRecordsTable> {
  $$AiUsageRecordsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get agentId =>
      $composableBuilder(column: $table.agentId, builder: (column) => column);

  GeneratedColumn<String> get agentName =>
      $composableBuilder(column: $table.agentName, builder: (column) => column);

  GeneratedColumn<String> get taskId =>
      $composableBuilder(column: $table.taskId, builder: (column) => column);

  GeneratedColumn<String> get taskTitle =>
      $composableBuilder(column: $table.taskTitle, builder: (column) => column);

  GeneratedColumn<String> get taskCategory => $composableBuilder(
    column: $table.taskCategory,
    builder: (column) => column,
  );

  GeneratedColumn<String> get messageId =>
      $composableBuilder(column: $table.messageId, builder: (column) => column);

  GeneratedColumn<String> get modelId =>
      $composableBuilder(column: $table.modelId, builder: (column) => column);

  GeneratedColumn<String> get modelName =>
      $composableBuilder(column: $table.modelName, builder: (column) => column);

  GeneratedColumn<String> get modelIdentifier => $composableBuilder(
    column: $table.modelIdentifier,
    builder: (column) => column,
  );

  GeneratedColumn<String> get providerId => $composableBuilder(
    column: $table.providerId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get providerName => $composableBuilder(
    column: $table.providerName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get providerKind => $composableBuilder(
    column: $table.providerKind,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isLocal =>
      $composableBuilder(column: $table.isLocal, builder: (column) => column);

  GeneratedColumn<int> get iterationNumber => $composableBuilder(
    column: $table.iterationNumber,
    builder: (column) => column,
  );

  GeneratedColumn<int> get inputTokens => $composableBuilder(
    column: $table.inputTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get outputTokens => $composableBuilder(
    column: $table.outputTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get reasoningTokens => $composableBuilder(
    column: $table.reasoningTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get cachedTokens => $composableBuilder(
    column: $table.cachedTokens,
    builder: (column) => column,
  );

  GeneratedColumn<int> get imageCount => $composableBuilder(
    column: $table.imageCount,
    builder: (column) => column,
  );

  GeneratedColumn<double> get audioSeconds => $composableBuilder(
    column: $table.audioSeconds,
    builder: (column) => column,
  );

  GeneratedColumn<double> get videoSeconds => $composableBuilder(
    column: $table.videoSeconds,
    builder: (column) => column,
  );

  GeneratedColumn<int> get toolCallsCount => $composableBuilder(
    column: $table.toolCallsCount,
    builder: (column) => column,
  );

  GeneratedColumn<String> get toolNamesJson => $composableBuilder(
    column: $table.toolNamesJson,
    builder: (column) => column,
  );

  GeneratedColumn<double> get toolCostUsd => $composableBuilder(
    column: $table.toolCostUsd,
    builder: (column) => column,
  );

  GeneratedColumn<double> get apiCostUsd => $composableBuilder(
    column: $table.apiCostUsd,
    builder: (column) => column,
  );

  GeneratedColumn<double> get totalCostUsd => $composableBuilder(
    column: $table.totalCostUsd,
    builder: (column) => column,
  );

  GeneratedColumn<String> get costSource => $composableBuilder(
    column: $table.costSource,
    builder: (column) => column,
  );

  GeneratedColumn<String> get usageSource => $composableBuilder(
    column: $table.usageSource,
    builder: (column) => column,
  );

  GeneratedColumn<String> get pricingSnapshotJson => $composableBuilder(
    column: $table.pricingSnapshotJson,
    builder: (column) => column,
  );

  GeneratedColumn<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get errorMessage => $composableBuilder(
    column: $table.errorMessage,
    builder: (column) => column,
  );

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$AiUsageRecordsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AiUsageRecordsTable,
          AiUsageRecordRow,
          $$AiUsageRecordsTableFilterComposer,
          $$AiUsageRecordsTableOrderingComposer,
          $$AiUsageRecordsTableAnnotationComposer,
          $$AiUsageRecordsTableCreateCompanionBuilder,
          $$AiUsageRecordsTableUpdateCompanionBuilder,
          (
            AiUsageRecordRow,
            BaseReferences<
              _$AppDatabase,
              $AiUsageRecordsTable,
              AiUsageRecordRow
            >,
          ),
          AiUsageRecordRow,
          PrefetchHooks Function()
        > {
  $$AiUsageRecordsTableTableManager(
    _$AppDatabase db,
    $AiUsageRecordsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AiUsageRecordsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AiUsageRecordsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AiUsageRecordsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> workspaceId = const Value.absent(),
                Value<String?> agentId = const Value.absent(),
                Value<String> agentName = const Value.absent(),
                Value<String> taskId = const Value.absent(),
                Value<String> taskTitle = const Value.absent(),
                Value<String> taskCategory = const Value.absent(),
                Value<String?> messageId = const Value.absent(),
                Value<String> modelId = const Value.absent(),
                Value<String> modelName = const Value.absent(),
                Value<String> modelIdentifier = const Value.absent(),
                Value<String> providerId = const Value.absent(),
                Value<String> providerName = const Value.absent(),
                Value<String> providerKind = const Value.absent(),
                Value<bool> isLocal = const Value.absent(),
                Value<int> iterationNumber = const Value.absent(),
                Value<int> inputTokens = const Value.absent(),
                Value<int> outputTokens = const Value.absent(),
                Value<int> reasoningTokens = const Value.absent(),
                Value<int> cachedTokens = const Value.absent(),
                Value<int> imageCount = const Value.absent(),
                Value<double> audioSeconds = const Value.absent(),
                Value<double> videoSeconds = const Value.absent(),
                Value<int> toolCallsCount = const Value.absent(),
                Value<String> toolNamesJson = const Value.absent(),
                Value<double> toolCostUsd = const Value.absent(),
                Value<double> apiCostUsd = const Value.absent(),
                Value<double> totalCostUsd = const Value.absent(),
                Value<String> costSource = const Value.absent(),
                Value<String> usageSource = const Value.absent(),
                Value<String> pricingSnapshotJson = const Value.absent(),
                Value<int> durationMs = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String?> errorMessage = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AiUsageRecordsCompanion(
                id: id,
                workspaceId: workspaceId,
                agentId: agentId,
                agentName: agentName,
                taskId: taskId,
                taskTitle: taskTitle,
                taskCategory: taskCategory,
                messageId: messageId,
                modelId: modelId,
                modelName: modelName,
                modelIdentifier: modelIdentifier,
                providerId: providerId,
                providerName: providerName,
                providerKind: providerKind,
                isLocal: isLocal,
                iterationNumber: iterationNumber,
                inputTokens: inputTokens,
                outputTokens: outputTokens,
                reasoningTokens: reasoningTokens,
                cachedTokens: cachedTokens,
                imageCount: imageCount,
                audioSeconds: audioSeconds,
                videoSeconds: videoSeconds,
                toolCallsCount: toolCallsCount,
                toolNamesJson: toolNamesJson,
                toolCostUsd: toolCostUsd,
                apiCostUsd: apiCostUsd,
                totalCostUsd: totalCostUsd,
                costSource: costSource,
                usageSource: usageSource,
                pricingSnapshotJson: pricingSnapshotJson,
                durationMs: durationMs,
                status: status,
                errorMessage: errorMessage,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String workspaceId,
                Value<String?> agentId = const Value.absent(),
                Value<String> agentName = const Value.absent(),
                required String taskId,
                Value<String> taskTitle = const Value.absent(),
                Value<String> taskCategory = const Value.absent(),
                Value<String?> messageId = const Value.absent(),
                required String modelId,
                required String modelName,
                required String modelIdentifier,
                required String providerId,
                required String providerName,
                required String providerKind,
                Value<bool> isLocal = const Value.absent(),
                Value<int> iterationNumber = const Value.absent(),
                Value<int> inputTokens = const Value.absent(),
                Value<int> outputTokens = const Value.absent(),
                Value<int> reasoningTokens = const Value.absent(),
                Value<int> cachedTokens = const Value.absent(),
                Value<int> imageCount = const Value.absent(),
                Value<double> audioSeconds = const Value.absent(),
                Value<double> videoSeconds = const Value.absent(),
                Value<int> toolCallsCount = const Value.absent(),
                Value<String> toolNamesJson = const Value.absent(),
                Value<double> toolCostUsd = const Value.absent(),
                Value<double> apiCostUsd = const Value.absent(),
                Value<double> totalCostUsd = const Value.absent(),
                Value<String> costSource = const Value.absent(),
                Value<String> usageSource = const Value.absent(),
                Value<String> pricingSnapshotJson = const Value.absent(),
                Value<int> durationMs = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String?> errorMessage = const Value.absent(),
                required int createdAt,
                Value<int> rowid = const Value.absent(),
              }) => AiUsageRecordsCompanion.insert(
                id: id,
                workspaceId: workspaceId,
                agentId: agentId,
                agentName: agentName,
                taskId: taskId,
                taskTitle: taskTitle,
                taskCategory: taskCategory,
                messageId: messageId,
                modelId: modelId,
                modelName: modelName,
                modelIdentifier: modelIdentifier,
                providerId: providerId,
                providerName: providerName,
                providerKind: providerKind,
                isLocal: isLocal,
                iterationNumber: iterationNumber,
                inputTokens: inputTokens,
                outputTokens: outputTokens,
                reasoningTokens: reasoningTokens,
                cachedTokens: cachedTokens,
                imageCount: imageCount,
                audioSeconds: audioSeconds,
                videoSeconds: videoSeconds,
                toolCallsCount: toolCallsCount,
                toolNamesJson: toolNamesJson,
                toolCostUsd: toolCostUsd,
                apiCostUsd: apiCostUsd,
                totalCostUsd: totalCostUsd,
                costSource: costSource,
                usageSource: usageSource,
                pricingSnapshotJson: pricingSnapshotJson,
                durationMs: durationMs,
                status: status,
                errorMessage: errorMessage,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AiUsageRecordsTable, AiUsageRecordRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $AiUsageRecordsTable,
                    AiUsageRecordRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AiUsageRecordsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AiUsageRecordsTable,
      AiUsageRecordRow,
      $$AiUsageRecordsTableFilterComposer,
      $$AiUsageRecordsTableOrderingComposer,
      $$AiUsageRecordsTableAnnotationComposer,
      $$AiUsageRecordsTableCreateCompanionBuilder,
      $$AiUsageRecordsTableUpdateCompanionBuilder,
      (
        AiUsageRecordRow,
        BaseReferences<_$AppDatabase, $AiUsageRecordsTable, AiUsageRecordRow>,
      ),
      AiUsageRecordRow,
      PrefetchHooks Function()
    >;
typedef $$ModelPricingRatesTableCreateCompanionBuilder =
    ModelPricingRatesCompanion Function({
      required String id,
      required String providerKind,
      required String modelPattern,
      Value<double> inputPer1MTokensUsd,
      Value<double> outputPer1MTokensUsd,
      Value<double> cachedInputPer1MTokensUsd,
      Value<double> reasoningPer1MTokensUsd,
      Value<double> imageCostUsd,
      Value<double> audioPerMinuteUsd,
      Value<double> videoPerSecondUsd,
      Value<double> toolCallCostUsd,
      Value<double> localComputePer1MTokensUsd,
      required int effectiveFrom,
      Value<String> notes,
      required int updatedAt,
      Value<int> rowid,
    });
typedef $$ModelPricingRatesTableUpdateCompanionBuilder =
    ModelPricingRatesCompanion Function({
      Value<String> id,
      Value<String> providerKind,
      Value<String> modelPattern,
      Value<double> inputPer1MTokensUsd,
      Value<double> outputPer1MTokensUsd,
      Value<double> cachedInputPer1MTokensUsd,
      Value<double> reasoningPer1MTokensUsd,
      Value<double> imageCostUsd,
      Value<double> audioPerMinuteUsd,
      Value<double> videoPerSecondUsd,
      Value<double> toolCallCostUsd,
      Value<double> localComputePer1MTokensUsd,
      Value<int> effectiveFrom,
      Value<String> notes,
      Value<int> updatedAt,
      Value<int> rowid,
    });

class $$ModelPricingRatesTableFilterComposer
    extends Composer<_$AppDatabase, $ModelPricingRatesTable> {
  $$ModelPricingRatesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get providerKind => $composableBuilder(
    column: $table.providerKind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get modelPattern => $composableBuilder(
    column: $table.modelPattern,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get inputPer1MTokensUsd => $composableBuilder(
    column: $table.inputPer1MTokensUsd,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get outputPer1MTokensUsd => $composableBuilder(
    column: $table.outputPer1MTokensUsd,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get cachedInputPer1MTokensUsd => $composableBuilder(
    column: $table.cachedInputPer1MTokensUsd,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get reasoningPer1MTokensUsd => $composableBuilder(
    column: $table.reasoningPer1MTokensUsd,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get imageCostUsd => $composableBuilder(
    column: $table.imageCostUsd,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get audioPerMinuteUsd => $composableBuilder(
    column: $table.audioPerMinuteUsd,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get videoPerSecondUsd => $composableBuilder(
    column: $table.videoPerSecondUsd,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get toolCallCostUsd => $composableBuilder(
    column: $table.toolCallCostUsd,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get localComputePer1MTokensUsd => $composableBuilder(
    column: $table.localComputePer1MTokensUsd,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get effectiveFrom => $composableBuilder(
    column: $table.effectiveFrom,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ModelPricingRatesTableOrderingComposer
    extends Composer<_$AppDatabase, $ModelPricingRatesTable> {
  $$ModelPricingRatesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get providerKind => $composableBuilder(
    column: $table.providerKind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get modelPattern => $composableBuilder(
    column: $table.modelPattern,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get inputPer1MTokensUsd => $composableBuilder(
    column: $table.inputPer1MTokensUsd,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get outputPer1MTokensUsd => $composableBuilder(
    column: $table.outputPer1MTokensUsd,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get cachedInputPer1MTokensUsd => $composableBuilder(
    column: $table.cachedInputPer1MTokensUsd,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get reasoningPer1MTokensUsd => $composableBuilder(
    column: $table.reasoningPer1MTokensUsd,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get imageCostUsd => $composableBuilder(
    column: $table.imageCostUsd,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get audioPerMinuteUsd => $composableBuilder(
    column: $table.audioPerMinuteUsd,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get videoPerSecondUsd => $composableBuilder(
    column: $table.videoPerSecondUsd,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get toolCallCostUsd => $composableBuilder(
    column: $table.toolCallCostUsd,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get localComputePer1MTokensUsd => $composableBuilder(
    column: $table.localComputePer1MTokensUsd,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get effectiveFrom => $composableBuilder(
    column: $table.effectiveFrom,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get notes => $composableBuilder(
    column: $table.notes,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ModelPricingRatesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ModelPricingRatesTable> {
  $$ModelPricingRatesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get providerKind => $composableBuilder(
    column: $table.providerKind,
    builder: (column) => column,
  );

  GeneratedColumn<String> get modelPattern => $composableBuilder(
    column: $table.modelPattern,
    builder: (column) => column,
  );

  GeneratedColumn<double> get inputPer1MTokensUsd => $composableBuilder(
    column: $table.inputPer1MTokensUsd,
    builder: (column) => column,
  );

  GeneratedColumn<double> get outputPer1MTokensUsd => $composableBuilder(
    column: $table.outputPer1MTokensUsd,
    builder: (column) => column,
  );

  GeneratedColumn<double> get cachedInputPer1MTokensUsd => $composableBuilder(
    column: $table.cachedInputPer1MTokensUsd,
    builder: (column) => column,
  );

  GeneratedColumn<double> get reasoningPer1MTokensUsd => $composableBuilder(
    column: $table.reasoningPer1MTokensUsd,
    builder: (column) => column,
  );

  GeneratedColumn<double> get imageCostUsd => $composableBuilder(
    column: $table.imageCostUsd,
    builder: (column) => column,
  );

  GeneratedColumn<double> get audioPerMinuteUsd => $composableBuilder(
    column: $table.audioPerMinuteUsd,
    builder: (column) => column,
  );

  GeneratedColumn<double> get videoPerSecondUsd => $composableBuilder(
    column: $table.videoPerSecondUsd,
    builder: (column) => column,
  );

  GeneratedColumn<double> get toolCallCostUsd => $composableBuilder(
    column: $table.toolCallCostUsd,
    builder: (column) => column,
  );

  GeneratedColumn<double> get localComputePer1MTokensUsd => $composableBuilder(
    column: $table.localComputePer1MTokensUsd,
    builder: (column) => column,
  );

  GeneratedColumn<int> get effectiveFrom => $composableBuilder(
    column: $table.effectiveFrom,
    builder: (column) => column,
  );

  GeneratedColumn<String> get notes =>
      $composableBuilder(column: $table.notes, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$ModelPricingRatesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ModelPricingRatesTable,
          ModelPricingRateRow,
          $$ModelPricingRatesTableFilterComposer,
          $$ModelPricingRatesTableOrderingComposer,
          $$ModelPricingRatesTableAnnotationComposer,
          $$ModelPricingRatesTableCreateCompanionBuilder,
          $$ModelPricingRatesTableUpdateCompanionBuilder,
          (
            ModelPricingRateRow,
            BaseReferences<
              _$AppDatabase,
              $ModelPricingRatesTable,
              ModelPricingRateRow
            >,
          ),
          ModelPricingRateRow,
          PrefetchHooks Function()
        > {
  $$ModelPricingRatesTableTableManager(
    _$AppDatabase db,
    $ModelPricingRatesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ModelPricingRatesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ModelPricingRatesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ModelPricingRatesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> providerKind = const Value.absent(),
                Value<String> modelPattern = const Value.absent(),
                Value<double> inputPer1MTokensUsd = const Value.absent(),
                Value<double> outputPer1MTokensUsd = const Value.absent(),
                Value<double> cachedInputPer1MTokensUsd = const Value.absent(),
                Value<double> reasoningPer1MTokensUsd = const Value.absent(),
                Value<double> imageCostUsd = const Value.absent(),
                Value<double> audioPerMinuteUsd = const Value.absent(),
                Value<double> videoPerSecondUsd = const Value.absent(),
                Value<double> toolCallCostUsd = const Value.absent(),
                Value<double> localComputePer1MTokensUsd = const Value.absent(),
                Value<int> effectiveFrom = const Value.absent(),
                Value<String> notes = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ModelPricingRatesCompanion(
                id: id,
                providerKind: providerKind,
                modelPattern: modelPattern,
                inputPer1MTokensUsd: inputPer1MTokensUsd,
                outputPer1MTokensUsd: outputPer1MTokensUsd,
                cachedInputPer1MTokensUsd: cachedInputPer1MTokensUsd,
                reasoningPer1MTokensUsd: reasoningPer1MTokensUsd,
                imageCostUsd: imageCostUsd,
                audioPerMinuteUsd: audioPerMinuteUsd,
                videoPerSecondUsd: videoPerSecondUsd,
                toolCallCostUsd: toolCallCostUsd,
                localComputePer1MTokensUsd: localComputePer1MTokensUsd,
                effectiveFrom: effectiveFrom,
                notes: notes,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String providerKind,
                required String modelPattern,
                Value<double> inputPer1MTokensUsd = const Value.absent(),
                Value<double> outputPer1MTokensUsd = const Value.absent(),
                Value<double> cachedInputPer1MTokensUsd = const Value.absent(),
                Value<double> reasoningPer1MTokensUsd = const Value.absent(),
                Value<double> imageCostUsd = const Value.absent(),
                Value<double> audioPerMinuteUsd = const Value.absent(),
                Value<double> videoPerSecondUsd = const Value.absent(),
                Value<double> toolCallCostUsd = const Value.absent(),
                Value<double> localComputePer1MTokensUsd = const Value.absent(),
                required int effectiveFrom,
                Value<String> notes = const Value.absent(),
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ModelPricingRatesCompanion.insert(
                id: id,
                providerKind: providerKind,
                modelPattern: modelPattern,
                inputPer1MTokensUsd: inputPer1MTokensUsd,
                outputPer1MTokensUsd: outputPer1MTokensUsd,
                cachedInputPer1MTokensUsd: cachedInputPer1MTokensUsd,
                reasoningPer1MTokensUsd: reasoningPer1MTokensUsd,
                imageCostUsd: imageCostUsd,
                audioPerMinuteUsd: audioPerMinuteUsd,
                videoPerSecondUsd: videoPerSecondUsd,
                toolCallCostUsd: toolCallCostUsd,
                localComputePer1MTokensUsd: localComputePer1MTokensUsd,
                effectiveFrom: effectiveFrom,
                notes: notes,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ModelPricingRatesTable, ModelPricingRateRow>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $ModelPricingRatesTable,
                    ModelPricingRateRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ModelPricingRatesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ModelPricingRatesTable,
      ModelPricingRateRow,
      $$ModelPricingRatesTableFilterComposer,
      $$ModelPricingRatesTableOrderingComposer,
      $$ModelPricingRatesTableAnnotationComposer,
      $$ModelPricingRatesTableCreateCompanionBuilder,
      $$ModelPricingRatesTableUpdateCompanionBuilder,
      (
        ModelPricingRateRow,
        BaseReferences<
          _$AppDatabase,
          $ModelPricingRatesTable,
          ModelPricingRateRow
        >,
      ),
      ModelPricingRateRow,
      PrefetchHooks Function()
    >;
typedef $$UsageBudgetRulesTableCreateCompanionBuilder =
    UsageBudgetRulesCompanion Function({
      required String id,
      required String workspaceId,
      required String scope,
      Value<String> targetId,
      Value<String> targetLabel,
      Value<String> period,
      required double limitUsd,
      Value<String> policy,
      Value<String?> fallbackModelId,
      Value<bool> enabled,
      required int updatedAt,
      Value<int> rowid,
    });
typedef $$UsageBudgetRulesTableUpdateCompanionBuilder =
    UsageBudgetRulesCompanion Function({
      Value<String> id,
      Value<String> workspaceId,
      Value<String> scope,
      Value<String> targetId,
      Value<String> targetLabel,
      Value<String> period,
      Value<double> limitUsd,
      Value<String> policy,
      Value<String?> fallbackModelId,
      Value<bool> enabled,
      Value<int> updatedAt,
      Value<int> rowid,
    });

class $$UsageBudgetRulesTableFilterComposer
    extends Composer<_$AppDatabase, $UsageBudgetRulesTable> {
  $$UsageBudgetRulesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scope => $composableBuilder(
    column: $table.scope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get targetId => $composableBuilder(
    column: $table.targetId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get targetLabel => $composableBuilder(
    column: $table.targetLabel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get period => $composableBuilder(
    column: $table.period,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get limitUsd => $composableBuilder(
    column: $table.limitUsd,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get policy => $composableBuilder(
    column: $table.policy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fallbackModelId => $composableBuilder(
    column: $table.fallbackModelId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$UsageBudgetRulesTableOrderingComposer
    extends Composer<_$AppDatabase, $UsageBudgetRulesTable> {
  $$UsageBudgetRulesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scope => $composableBuilder(
    column: $table.scope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get targetId => $composableBuilder(
    column: $table.targetId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get targetLabel => $composableBuilder(
    column: $table.targetLabel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get period => $composableBuilder(
    column: $table.period,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get limitUsd => $composableBuilder(
    column: $table.limitUsd,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get policy => $composableBuilder(
    column: $table.policy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fallbackModelId => $composableBuilder(
    column: $table.fallbackModelId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get enabled => $composableBuilder(
    column: $table.enabled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$UsageBudgetRulesTableAnnotationComposer
    extends Composer<_$AppDatabase, $UsageBudgetRulesTable> {
  $$UsageBudgetRulesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get workspaceId => $composableBuilder(
    column: $table.workspaceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get scope =>
      $composableBuilder(column: $table.scope, builder: (column) => column);

  GeneratedColumn<String> get targetId =>
      $composableBuilder(column: $table.targetId, builder: (column) => column);

  GeneratedColumn<String> get targetLabel => $composableBuilder(
    column: $table.targetLabel,
    builder: (column) => column,
  );

  GeneratedColumn<String> get period =>
      $composableBuilder(column: $table.period, builder: (column) => column);

  GeneratedColumn<double> get limitUsd =>
      $composableBuilder(column: $table.limitUsd, builder: (column) => column);

  GeneratedColumn<String> get policy =>
      $composableBuilder(column: $table.policy, builder: (column) => column);

  GeneratedColumn<String> get fallbackModelId => $composableBuilder(
    column: $table.fallbackModelId,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get enabled =>
      $composableBuilder(column: $table.enabled, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$UsageBudgetRulesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $UsageBudgetRulesTable,
          UsageBudgetRuleRow,
          $$UsageBudgetRulesTableFilterComposer,
          $$UsageBudgetRulesTableOrderingComposer,
          $$UsageBudgetRulesTableAnnotationComposer,
          $$UsageBudgetRulesTableCreateCompanionBuilder,
          $$UsageBudgetRulesTableUpdateCompanionBuilder,
          (
            UsageBudgetRuleRow,
            BaseReferences<
              _$AppDatabase,
              $UsageBudgetRulesTable,
              UsageBudgetRuleRow
            >,
          ),
          UsageBudgetRuleRow,
          PrefetchHooks Function()
        > {
  $$UsageBudgetRulesTableTableManager(
    _$AppDatabase db,
    $UsageBudgetRulesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$UsageBudgetRulesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$UsageBudgetRulesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$UsageBudgetRulesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> workspaceId = const Value.absent(),
                Value<String> scope = const Value.absent(),
                Value<String> targetId = const Value.absent(),
                Value<String> targetLabel = const Value.absent(),
                Value<String> period = const Value.absent(),
                Value<double> limitUsd = const Value.absent(),
                Value<String> policy = const Value.absent(),
                Value<String?> fallbackModelId = const Value.absent(),
                Value<bool> enabled = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => UsageBudgetRulesCompanion(
                id: id,
                workspaceId: workspaceId,
                scope: scope,
                targetId: targetId,
                targetLabel: targetLabel,
                period: period,
                limitUsd: limitUsd,
                policy: policy,
                fallbackModelId: fallbackModelId,
                enabled: enabled,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String workspaceId,
                required String scope,
                Value<String> targetId = const Value.absent(),
                Value<String> targetLabel = const Value.absent(),
                Value<String> period = const Value.absent(),
                required double limitUsd,
                Value<String> policy = const Value.absent(),
                Value<String?> fallbackModelId = const Value.absent(),
                Value<bool> enabled = const Value.absent(),
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => UsageBudgetRulesCompanion.insert(
                id: id,
                workspaceId: workspaceId,
                scope: scope,
                targetId: targetId,
                targetLabel: targetLabel,
                period: period,
                limitUsd: limitUsd,
                policy: policy,
                fallbackModelId: fallbackModelId,
                enabled: enabled,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$UsageBudgetRulesTable, UsageBudgetRuleRow>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $UsageBudgetRulesTable,
                    UsageBudgetRuleRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$UsageBudgetRulesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $UsageBudgetRulesTable,
      UsageBudgetRuleRow,
      $$UsageBudgetRulesTableFilterComposer,
      $$UsageBudgetRulesTableOrderingComposer,
      $$UsageBudgetRulesTableAnnotationComposer,
      $$UsageBudgetRulesTableCreateCompanionBuilder,
      $$UsageBudgetRulesTableUpdateCompanionBuilder,
      (
        UsageBudgetRuleRow,
        BaseReferences<
          _$AppDatabase,
          $UsageBudgetRulesTable,
          UsageBudgetRuleRow
        >,
      ),
      UsageBudgetRuleRow,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$WorkspacesTableTableManager get workspaces =>
      $$WorkspacesTableTableManager(_db, _db.workspaces);
  $$RegistryMetaTableTableManager get registryMeta =>
      $$RegistryMetaTableTableManager(_db, _db.registryMeta);
  $$AgentsTableTableManager get agents =>
      $$AgentsTableTableManager(_db, _db.agents);
  $$AgentRelationshipsTableTableManager get agentRelationships =>
      $$AgentRelationshipsTableTableManager(_db, _db.agentRelationships);
  $$AgentSoulsTableTableManager get agentSouls =>
      $$AgentSoulsTableTableManager(_db, _db.agentSouls);
  $$AgentBrainsTableTableManager get agentBrains =>
      $$AgentBrainsTableTableManager(_db, _db.agentBrains);
  $$AgentPermissionsTableTableTableManager get agentPermissionsTable =>
      $$AgentPermissionsTableTableTableManager(_db, _db.agentPermissionsTable);
  $$AgentMemoriesTableTableManager get agentMemories =>
      $$AgentMemoriesTableTableManager(_db, _db.agentMemories);
  $$AgentConversationsTableTableManager get agentConversations =>
      $$AgentConversationsTableTableManager(_db, _db.agentConversations);
  $$AgentMessagesTableTableManager get agentMessages =>
      $$AgentMessagesTableTableManager(_db, _db.agentMessages);
  $$AgentSkillsTableTableManager get agentSkills =>
      $$AgentSkillsTableTableManager(_db, _db.agentSkills);
  $$AgentToolsTableTableManager get agentTools =>
      $$AgentToolsTableTableManager(_db, _db.agentTools);
  $$AgentMcpServersTableTableManager get agentMcpServers =>
      $$AgentMcpServersTableTableManager(_db, _db.agentMcpServers);
  $$AgentKnowledgeFilesTableTableManager get agentKnowledgeFiles =>
      $$AgentKnowledgeFilesTableTableManager(_db, _db.agentKnowledgeFiles);
  $$AgentExecutionLogsTableTableManager get agentExecutionLogs =>
      $$AgentExecutionLogsTableTableManager(_db, _db.agentExecutionLogs);
  $$StudioPrefsTableTableManager get studioPrefs =>
      $$StudioPrefsTableTableManager(_db, _db.studioPrefs);
  $$ProviderConnectionsTableTableManager get providerConnections =>
      $$ProviderConnectionsTableTableManager(_db, _db.providerConnections);
  $$WorkspaceModelsTableTableManager get workspaceModels =>
      $$WorkspaceModelsTableTableManager(_db, _db.workspaceModels);
  $$ModelPlaygroundConversationsTableTableManager
  get modelPlaygroundConversations =>
      $$ModelPlaygroundConversationsTableTableManager(
        _db,
        _db.modelPlaygroundConversations,
      );
  $$ModelPlaygroundMessagesTableTableManager get modelPlaygroundMessages =>
      $$ModelPlaygroundMessagesTableTableManager(
        _db,
        _db.modelPlaygroundMessages,
      );
  $$SpeechProviderConnectionsTableTableManager get speechProviderConnections =>
      $$SpeechProviderConnectionsTableTableManager(
        _db,
        _db.speechProviderConnections,
      );
  $$WorkspaceSpeechSettingsTableTableTableManager
  get workspaceSpeechSettingsTable =>
      $$WorkspaceSpeechSettingsTableTableTableManager(
        _db,
        _db.workspaceSpeechSettingsTable,
      );
  $$GeneratedMediaItemsTableTableManager get generatedMediaItems =>
      $$GeneratedMediaItemsTableTableManager(_db, _db.generatedMediaItems);
  $$AiUsageRecordsTableTableManager get aiUsageRecords =>
      $$AiUsageRecordsTableTableManager(_db, _db.aiUsageRecords);
  $$ModelPricingRatesTableTableManager get modelPricingRates =>
      $$ModelPricingRatesTableTableManager(_db, _db.modelPricingRates);
  $$UsageBudgetRulesTableTableManager get usageBudgetRules =>
      $$UsageBudgetRulesTableTableManager(_db, _db.usageBudgetRules);
}
