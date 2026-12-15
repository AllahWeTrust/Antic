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
  final String identityNotes;
  const AgentSoulRow({
    required this.agentId,
    required this.purpose,
    required this.personality,
    required this.systemInstructions,
    required this.identityNotes,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['agent_id'] = Variable<String>(agentId);
    map['purpose'] = Variable<String>(purpose);
    map['personality'] = Variable<String>(personality);
    map['system_instructions'] = Variable<String>(systemInstructions);
    map['identity_notes'] = Variable<String>(identityNotes);
    return map;
  }

  AgentSoulsCompanion toCompanion(bool nullToAbsent) {
    return AgentSoulsCompanion(
      agentId: Value(agentId),
      purpose: Value(purpose),
      personality: Value(personality),
      systemInstructions: Value(systemInstructions),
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
      'identityNotes': serializer.toJson<String>(identityNotes),
    };
  }

  AgentSoulRow copyWith({
    String? agentId,
    String? purpose,
    String? personality,
    String? systemInstructions,
    String? identityNotes,
  }) => AgentSoulRow(
    agentId: agentId ?? this.agentId,
    purpose: purpose ?? this.purpose,
    personality: personality ?? this.personality,
    systemInstructions: systemInstructions ?? this.systemInstructions,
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
          other.identityNotes == this.identityNotes);
}

class AgentSoulsCompanion extends UpdateCompanion<AgentSoulRow> {
  final Value<String> agentId;
  final Value<String> purpose;
  final Value<String> personality;
  final Value<String> systemInstructions;
  final Value<String> identityNotes;
  final Value<int> rowid;
  const AgentSoulsCompanion({
    this.agentId = const Value.absent(),
    this.purpose = const Value.absent(),
    this.personality = const Value.absent(),
    this.systemInstructions = const Value.absent(),
    this.identityNotes = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentSoulsCompanion.insert({
    required String agentId,
    this.purpose = const Value.absent(),
    this.personality = const Value.absent(),
    this.systemInstructions = const Value.absent(),
    this.identityNotes = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : agentId = Value(agentId);
  static Insertable<AgentSoulRow> custom({
    Expression<String>? agentId,
    Expression<String>? purpose,
    Expression<String>? personality,
    Expression<String>? systemInstructions,
    Expression<String>? identityNotes,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (agentId != null) 'agent_id': agentId,
      if (purpose != null) 'purpose': purpose,
      if (personality != null) 'personality': personality,
      if (systemInstructions != null) 'system_instructions': systemInstructions,
      if (identityNotes != null) 'identity_notes': identityNotes,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AgentSoulsCompanion copyWith({
    Value<String>? agentId,
    Value<String>? purpose,
    Value<String>? personality,
    Value<String>? systemInstructions,
    Value<String>? identityNotes,
    Value<int>? rowid,
  }) {
    return AgentSoulsCompanion(
      agentId: agentId ?? this.agentId,
      purpose: purpose ?? this.purpose,
      personality: personality ?? this.personality,
      systemInstructions: systemInstructions ?? this.systemInstructions,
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
    defaultValue: const Constant('claude-3.7-sonnet'),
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
    reasoningMode,
    temperature,
    maxTokens,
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
    if (data.containsKey('reasoning_mode')) {
      context.handle(
        _reasoningModeMeta,
        reasoningMode.isAcceptableOrUnknown(
          data['reasoning_mode']!,
          _reasoningModeMeta,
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
    if (data.containsKey('max_tokens')) {
      context.handle(
        _maxTokensMeta,
        maxTokens.isAcceptableOrUnknown(data['max_tokens']!, _maxTokensMeta),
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
      reasoningMode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reasoning_mode'],
      )!,
      temperature: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}temperature'],
      )!,
      maxTokens: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}max_tokens'],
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
  final String reasoningMode;
  final double temperature;
  final int maxTokens;
  final bool isLocalModel;
  final String apiCredentialRef;
  const AgentBrainRow({
    required this.agentId,
    required this.provider,
    required this.modelName,
    required this.fallbackModel,
    required this.reasoningMode,
    required this.temperature,
    required this.maxTokens,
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
    map['reasoning_mode'] = Variable<String>(reasoningMode);
    map['temperature'] = Variable<double>(temperature);
    map['max_tokens'] = Variable<int>(maxTokens);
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
      reasoningMode: Value(reasoningMode),
      temperature: Value(temperature),
      maxTokens: Value(maxTokens),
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
      reasoningMode: serializer.fromJson<String>(json['reasoningMode']),
      temperature: serializer.fromJson<double>(json['temperature']),
      maxTokens: serializer.fromJson<int>(json['maxTokens']),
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
      'reasoningMode': serializer.toJson<String>(reasoningMode),
      'temperature': serializer.toJson<double>(temperature),
      'maxTokens': serializer.toJson<int>(maxTokens),
      'isLocalModel': serializer.toJson<bool>(isLocalModel),
      'apiCredentialRef': serializer.toJson<String>(apiCredentialRef),
    };
  }

  AgentBrainRow copyWith({
    String? agentId,
    String? provider,
    String? modelName,
    String? fallbackModel,
    String? reasoningMode,
    double? temperature,
    int? maxTokens,
    bool? isLocalModel,
    String? apiCredentialRef,
  }) => AgentBrainRow(
    agentId: agentId ?? this.agentId,
    provider: provider ?? this.provider,
    modelName: modelName ?? this.modelName,
    fallbackModel: fallbackModel ?? this.fallbackModel,
    reasoningMode: reasoningMode ?? this.reasoningMode,
    temperature: temperature ?? this.temperature,
    maxTokens: maxTokens ?? this.maxTokens,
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
      reasoningMode: data.reasoningMode.present
          ? data.reasoningMode.value
          : this.reasoningMode,
      temperature: data.temperature.present
          ? data.temperature.value
          : this.temperature,
      maxTokens: data.maxTokens.present ? data.maxTokens.value : this.maxTokens,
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
          ..write('reasoningMode: $reasoningMode, ')
          ..write('temperature: $temperature, ')
          ..write('maxTokens: $maxTokens, ')
          ..write('isLocalModel: $isLocalModel, ')
          ..write('apiCredentialRef: $apiCredentialRef')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    agentId,
    provider,
    modelName,
    fallbackModel,
    reasoningMode,
    temperature,
    maxTokens,
    isLocalModel,
    apiCredentialRef,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentBrainRow &&
          other.agentId == this.agentId &&
          other.provider == this.provider &&
          other.modelName == this.modelName &&
          other.fallbackModel == this.fallbackModel &&
          other.reasoningMode == this.reasoningMode &&
          other.temperature == this.temperature &&
          other.maxTokens == this.maxTokens &&
          other.isLocalModel == this.isLocalModel &&
          other.apiCredentialRef == this.apiCredentialRef);
}

class AgentBrainsCompanion extends UpdateCompanion<AgentBrainRow> {
  final Value<String> agentId;
  final Value<String> provider;
  final Value<String> modelName;
  final Value<String> fallbackModel;
  final Value<String> reasoningMode;
  final Value<double> temperature;
  final Value<int> maxTokens;
  final Value<bool> isLocalModel;
  final Value<String> apiCredentialRef;
  final Value<int> rowid;
  const AgentBrainsCompanion({
    this.agentId = const Value.absent(),
    this.provider = const Value.absent(),
    this.modelName = const Value.absent(),
    this.fallbackModel = const Value.absent(),
    this.reasoningMode = const Value.absent(),
    this.temperature = const Value.absent(),
    this.maxTokens = const Value.absent(),
    this.isLocalModel = const Value.absent(),
    this.apiCredentialRef = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentBrainsCompanion.insert({
    required String agentId,
    this.provider = const Value.absent(),
    this.modelName = const Value.absent(),
    this.fallbackModel = const Value.absent(),
    this.reasoningMode = const Value.absent(),
    this.temperature = const Value.absent(),
    this.maxTokens = const Value.absent(),
    this.isLocalModel = const Value.absent(),
    this.apiCredentialRef = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : agentId = Value(agentId);
  static Insertable<AgentBrainRow> custom({
    Expression<String>? agentId,
    Expression<String>? provider,
    Expression<String>? modelName,
    Expression<String>? fallbackModel,
    Expression<String>? reasoningMode,
    Expression<double>? temperature,
    Expression<int>? maxTokens,
    Expression<bool>? isLocalModel,
    Expression<String>? apiCredentialRef,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (agentId != null) 'agent_id': agentId,
      if (provider != null) 'provider': provider,
      if (modelName != null) 'model_name': modelName,
      if (fallbackModel != null) 'fallback_model': fallbackModel,
      if (reasoningMode != null) 'reasoning_mode': reasoningMode,
      if (temperature != null) 'temperature': temperature,
      if (maxTokens != null) 'max_tokens': maxTokens,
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
    Value<String>? reasoningMode,
    Value<double>? temperature,
    Value<int>? maxTokens,
    Value<bool>? isLocalModel,
    Value<String>? apiCredentialRef,
    Value<int>? rowid,
  }) {
    return AgentBrainsCompanion(
      agentId: agentId ?? this.agentId,
      provider: provider ?? this.provider,
      modelName: modelName ?? this.modelName,
      fallbackModel: fallbackModel ?? this.fallbackModel,
      reasoningMode: reasoningMode ?? this.reasoningMode,
      temperature: temperature ?? this.temperature,
      maxTokens: maxTokens ?? this.maxTokens,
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
    if (reasoningMode.present) {
      map['reasoning_mode'] = Variable<String>(reasoningMode.value);
    }
    if (temperature.present) {
      map['temperature'] = Variable<double>(temperature.value);
    }
    if (maxTokens.present) {
      map['max_tokens'] = Variable<int>(maxTokens.value);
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
          ..write('reasoningMode: $reasoningMode, ')
          ..write('temperature: $temperature, ')
          ..write('maxTokens: $maxTokens, ')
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
  @override
  List<GeneratedColumn> get $columns => [
    agentId,
    readKnowledge,
    executeTools,
    canDelegate,
    canCommunicate,
    allowExternalNetwork,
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
  const AgentPermissionsRow({
    required this.agentId,
    required this.readKnowledge,
    required this.executeTools,
    required this.canDelegate,
    required this.canCommunicate,
    required this.allowExternalNetwork,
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
    };
  }

  AgentPermissionsRow copyWith({
    String? agentId,
    bool? readKnowledge,
    bool? executeTools,
    bool? canDelegate,
    bool? canCommunicate,
    bool? allowExternalNetwork,
  }) => AgentPermissionsRow(
    agentId: agentId ?? this.agentId,
    readKnowledge: readKnowledge ?? this.readKnowledge,
    executeTools: executeTools ?? this.executeTools,
    canDelegate: canDelegate ?? this.canDelegate,
    canCommunicate: canCommunicate ?? this.canCommunicate,
    allowExternalNetwork: allowExternalNetwork ?? this.allowExternalNetwork,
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
          ..write('allowExternalNetwork: $allowExternalNetwork')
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
          other.allowExternalNetwork == this.allowExternalNetwork);
}

class AgentPermissionsTableCompanion
    extends UpdateCompanion<AgentPermissionsRow> {
  final Value<String> agentId;
  final Value<bool> readKnowledge;
  final Value<bool> executeTools;
  final Value<bool> canDelegate;
  final Value<bool> canCommunicate;
  final Value<bool> allowExternalNetwork;
  final Value<int> rowid;
  const AgentPermissionsTableCompanion({
    this.agentId = const Value.absent(),
    this.readKnowledge = const Value.absent(),
    this.executeTools = const Value.absent(),
    this.canDelegate = const Value.absent(),
    this.canCommunicate = const Value.absent(),
    this.allowExternalNetwork = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentPermissionsTableCompanion.insert({
    required String agentId,
    this.readKnowledge = const Value.absent(),
    this.executeTools = const Value.absent(),
    this.canDelegate = const Value.absent(),
    this.canCommunicate = const Value.absent(),
    this.allowExternalNetwork = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : agentId = Value(agentId);
  static Insertable<AgentPermissionsRow> custom({
    Expression<String>? agentId,
    Expression<bool>? readKnowledge,
    Expression<bool>? executeTools,
    Expression<bool>? canDelegate,
    Expression<bool>? canCommunicate,
    Expression<bool>? allowExternalNetwork,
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
    Value<int>? rowid,
  }) {
    return AgentPermissionsTableCompanion(
      agentId: agentId ?? this.agentId,
      readKnowledge: readKnowledge ?? this.readKnowledge,
      executeTools: executeTools ?? this.executeTools,
      canDelegate: canDelegate ?? this.canDelegate,
      canCommunicate: canCommunicate ?? this.canCommunicate,
      allowExternalNetwork: allowExternalNetwork ?? this.allowExternalNetwork,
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
    agentId,
    title,
    content,
    category,
    createdAt,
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
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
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
  final int createdAt;
  const AgentMemoryRow({
    required this.id,
    required this.agentId,
    required this.title,
    required this.content,
    required this.category,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['agent_id'] = Variable<String>(agentId);
    map['title'] = Variable<String>(title);
    map['content'] = Variable<String>(content);
    map['category'] = Variable<String>(category);
    map['created_at'] = Variable<int>(createdAt);
    return map;
  }

  AgentMemoriesCompanion toCompanion(bool nullToAbsent) {
    return AgentMemoriesCompanion(
      id: Value(id),
      agentId: Value(agentId),
      title: Value(title),
      content: Value(content),
      category: Value(category),
      createdAt: Value(createdAt),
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
      createdAt: serializer.fromJson<int>(json['createdAt']),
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
      'createdAt': serializer.toJson<int>(createdAt),
    };
  }

  AgentMemoryRow copyWith({
    String? id,
    String? agentId,
    String? title,
    String? content,
    String? category,
    int? createdAt,
  }) => AgentMemoryRow(
    id: id ?? this.id,
    agentId: agentId ?? this.agentId,
    title: title ?? this.title,
    content: content ?? this.content,
    category: category ?? this.category,
    createdAt: createdAt ?? this.createdAt,
  );
  AgentMemoryRow copyWithCompanion(AgentMemoriesCompanion data) {
    return AgentMemoryRow(
      id: data.id.present ? data.id.value : this.id,
      agentId: data.agentId.present ? data.agentId.value : this.agentId,
      title: data.title.present ? data.title.value : this.title,
      content: data.content.present ? data.content.value : this.content,
      category: data.category.present ? data.category.value : this.category,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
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
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, agentId, title, content, category, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentMemoryRow &&
          other.id == this.id &&
          other.agentId == this.agentId &&
          other.title == this.title &&
          other.content == this.content &&
          other.category == this.category &&
          other.createdAt == this.createdAt);
}

class AgentMemoriesCompanion extends UpdateCompanion<AgentMemoryRow> {
  final Value<String> id;
  final Value<String> agentId;
  final Value<String> title;
  final Value<String> content;
  final Value<String> category;
  final Value<int> createdAt;
  final Value<int> rowid;
  const AgentMemoriesCompanion({
    this.id = const Value.absent(),
    this.agentId = const Value.absent(),
    this.title = const Value.absent(),
    this.content = const Value.absent(),
    this.category = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentMemoriesCompanion.insert({
    required String id,
    required String agentId,
    required String title,
    required String content,
    required String category,
    required int createdAt,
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
    Expression<int>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (agentId != null) 'agent_id': agentId,
      if (title != null) 'title': title,
      if (content != null) 'content': content,
      if (category != null) 'category': category,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AgentMemoriesCompanion copyWith({
    Value<String>? id,
    Value<String>? agentId,
    Value<String>? title,
    Value<String>? content,
    Value<String>? category,
    Value<int>? createdAt,
    Value<int>? rowid,
  }) {
    return AgentMemoriesCompanion(
      id: id ?? this.id,
      agentId: agentId ?? this.agentId,
      title: title ?? this.title,
      content: content ?? this.content,
      category: category ?? this.category,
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
    return (StringBuffer('AgentMemoriesCompanion(')
          ..write('id: $id, ')
          ..write('agentId: $agentId, ')
          ..write('title: $title, ')
          ..write('content: $content, ')
          ..write('category: $category, ')
          ..write('createdAt: $createdAt, ')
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
  @override
  List<GeneratedColumn> get $columns => [
    id,
    agentId,
    name,
    description,
    enabled,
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
  const AgentSkillRow({
    required this.id,
    required this.agentId,
    required this.name,
    required this.description,
    required this.enabled,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['agent_id'] = Variable<String>(agentId);
    map['name'] = Variable<String>(name);
    map['description'] = Variable<String>(description);
    map['enabled'] = Variable<bool>(enabled);
    return map;
  }

  AgentSkillsCompanion toCompanion(bool nullToAbsent) {
    return AgentSkillsCompanion(
      id: Value(id),
      agentId: Value(agentId),
      name: Value(name),
      description: Value(description),
      enabled: Value(enabled),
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
    };
  }

  AgentSkillRow copyWith({
    String? id,
    String? agentId,
    String? name,
    String? description,
    bool? enabled,
  }) => AgentSkillRow(
    id: id ?? this.id,
    agentId: agentId ?? this.agentId,
    name: name ?? this.name,
    description: description ?? this.description,
    enabled: enabled ?? this.enabled,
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
    );
  }

  @override
  String toString() {
    return (StringBuffer('AgentSkillRow(')
          ..write('id: $id, ')
          ..write('agentId: $agentId, ')
          ..write('name: $name, ')
          ..write('description: $description, ')
          ..write('enabled: $enabled')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, agentId, name, description, enabled);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentSkillRow &&
          other.id == this.id &&
          other.agentId == this.agentId &&
          other.name == this.name &&
          other.description == this.description &&
          other.enabled == this.enabled);
}

class AgentSkillsCompanion extends UpdateCompanion<AgentSkillRow> {
  final Value<String> id;
  final Value<String> agentId;
  final Value<String> name;
  final Value<String> description;
  final Value<bool> enabled;
  final Value<int> rowid;
  const AgentSkillsCompanion({
    this.id = const Value.absent(),
    this.agentId = const Value.absent(),
    this.name = const Value.absent(),
    this.description = const Value.absent(),
    this.enabled = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentSkillsCompanion.insert({
    required String id,
    required String agentId,
    required String name,
    required String description,
    this.enabled = const Value.absent(),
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
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (agentId != null) 'agent_id': agentId,
      if (name != null) 'name': name,
      if (description != null) 'description': description,
      if (enabled != null) 'enabled': enabled,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AgentSkillsCompanion copyWith({
    Value<String>? id,
    Value<String>? agentId,
    Value<String>? name,
    Value<String>? description,
    Value<bool>? enabled,
    Value<int>? rowid,
  }) {
    return AgentSkillsCompanion(
      id: id ?? this.id,
      agentId: agentId ?? this.agentId,
      name: name ?? this.name,
      description: description ?? this.description,
      enabled: enabled ?? this.enabled,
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
  @override
  List<GeneratedColumn> get $columns => [
    id,
    agentId,
    name,
    description,
    enabled,
    permissionLevel,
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
  const AgentToolRow({
    required this.id,
    required this.agentId,
    required this.name,
    required this.description,
    required this.enabled,
    required this.permissionLevel,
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
    };
  }

  AgentToolRow copyWith({
    String? id,
    String? agentId,
    String? name,
    String? description,
    bool? enabled,
    String? permissionLevel,
  }) => AgentToolRow(
    id: id ?? this.id,
    agentId: agentId ?? this.agentId,
    name: name ?? this.name,
    description: description ?? this.description,
    enabled: enabled ?? this.enabled,
    permissionLevel: permissionLevel ?? this.permissionLevel,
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
          ..write('permissionLevel: $permissionLevel')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, agentId, name, description, enabled, permissionLevel);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentToolRow &&
          other.id == this.id &&
          other.agentId == this.agentId &&
          other.name == this.name &&
          other.description == this.description &&
          other.enabled == this.enabled &&
          other.permissionLevel == this.permissionLevel);
}

class AgentToolsCompanion extends UpdateCompanion<AgentToolRow> {
  final Value<String> id;
  final Value<String> agentId;
  final Value<String> name;
  final Value<String> description;
  final Value<bool> enabled;
  final Value<String> permissionLevel;
  final Value<int> rowid;
  const AgentToolsCompanion({
    this.id = const Value.absent(),
    this.agentId = const Value.absent(),
    this.name = const Value.absent(),
    this.description = const Value.absent(),
    this.enabled = const Value.absent(),
    this.permissionLevel = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentToolsCompanion.insert({
    required String id,
    required String agentId,
    required String name,
    required String description,
    this.enabled = const Value.absent(),
    this.permissionLevel = const Value.absent(),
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
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (agentId != null) 'agent_id': agentId,
      if (name != null) 'name': name,
      if (description != null) 'description': description,
      if (enabled != null) 'enabled': enabled,
      if (permissionLevel != null) 'permission_level': permissionLevel,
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
    Value<int>? rowid,
  }) {
    return AgentToolsCompanion(
      id: id ?? this.id,
      agentId: agentId ?? this.agentId,
      name: name ?? this.name,
      description: description ?? this.description,
      enabled: enabled ?? this.enabled,
      permissionLevel: permissionLevel ?? this.permissionLevel,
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
  @override
  List<GeneratedColumn> get $columns => [
    id,
    agentId,
    name,
    endpoint,
    status,
    toolsSummary,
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
  const AgentMcpServerRow({
    required this.id,
    required this.agentId,
    required this.name,
    required this.endpoint,
    required this.status,
    required this.toolsSummary,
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
    };
  }

  AgentMcpServerRow copyWith({
    String? id,
    String? agentId,
    String? name,
    String? endpoint,
    String? status,
    String? toolsSummary,
  }) => AgentMcpServerRow(
    id: id ?? this.id,
    agentId: agentId ?? this.agentId,
    name: name ?? this.name,
    endpoint: endpoint ?? this.endpoint,
    status: status ?? this.status,
    toolsSummary: toolsSummary ?? this.toolsSummary,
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
          ..write('toolsSummary: $toolsSummary')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, agentId, name, endpoint, status, toolsSummary);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentMcpServerRow &&
          other.id == this.id &&
          other.agentId == this.agentId &&
          other.name == this.name &&
          other.endpoint == this.endpoint &&
          other.status == this.status &&
          other.toolsSummary == this.toolsSummary);
}

class AgentMcpServersCompanion extends UpdateCompanion<AgentMcpServerRow> {
  final Value<String> id;
  final Value<String> agentId;
  final Value<String> name;
  final Value<String> endpoint;
  final Value<String> status;
  final Value<String> toolsSummary;
  final Value<int> rowid;
  const AgentMcpServersCompanion({
    this.id = const Value.absent(),
    this.agentId = const Value.absent(),
    this.name = const Value.absent(),
    this.endpoint = const Value.absent(),
    this.status = const Value.absent(),
    this.toolsSummary = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentMcpServersCompanion.insert({
    required String id,
    required String agentId,
    required String name,
    required String endpoint,
    this.status = const Value.absent(),
    this.toolsSummary = const Value.absent(),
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
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (agentId != null) 'agent_id': agentId,
      if (name != null) 'name': name,
      if (endpoint != null) 'endpoint': endpoint,
      if (status != null) 'status': status,
      if (toolsSummary != null) 'tools_summary': toolsSummary,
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
    Value<int>? rowid,
  }) {
    return AgentMcpServersCompanion(
      id: id ?? this.id,
      agentId: agentId ?? this.agentId,
      name: name ?? this.name,
      endpoint: endpoint ?? this.endpoint,
      status: status ?? this.status,
      toolsSummary: toolsSummary ?? this.toolsSummary,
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
  @override
  List<GeneratedColumn> get $columns => [
    id,
    agentId,
    name,
    sourceType,
    sizeLabel,
    indexed,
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
  const AgentKnowledgeFileRow({
    required this.id,
    required this.agentId,
    required this.name,
    required this.sourceType,
    required this.sizeLabel,
    required this.indexed,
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
    };
  }

  AgentKnowledgeFileRow copyWith({
    String? id,
    String? agentId,
    String? name,
    String? sourceType,
    String? sizeLabel,
    bool? indexed,
  }) => AgentKnowledgeFileRow(
    id: id ?? this.id,
    agentId: agentId ?? this.agentId,
    name: name ?? this.name,
    sourceType: sourceType ?? this.sourceType,
    sizeLabel: sizeLabel ?? this.sizeLabel,
    indexed: indexed ?? this.indexed,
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
          ..write('indexed: $indexed')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, agentId, name, sourceType, sizeLabel, indexed);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AgentKnowledgeFileRow &&
          other.id == this.id &&
          other.agentId == this.agentId &&
          other.name == this.name &&
          other.sourceType == this.sourceType &&
          other.sizeLabel == this.sizeLabel &&
          other.indexed == this.indexed);
}

class AgentKnowledgeFilesCompanion
    extends UpdateCompanion<AgentKnowledgeFileRow> {
  final Value<String> id;
  final Value<String> agentId;
  final Value<String> name;
  final Value<String> sourceType;
  final Value<String> sizeLabel;
  final Value<bool> indexed;
  final Value<int> rowid;
  const AgentKnowledgeFilesCompanion({
    this.id = const Value.absent(),
    this.agentId = const Value.absent(),
    this.name = const Value.absent(),
    this.sourceType = const Value.absent(),
    this.sizeLabel = const Value.absent(),
    this.indexed = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AgentKnowledgeFilesCompanion.insert({
    required String id,
    required String agentId,
    required String name,
    required String sourceType,
    required String sizeLabel,
    this.indexed = const Value.absent(),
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
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (agentId != null) 'agent_id': agentId,
      if (name != null) 'name': name,
      if (sourceType != null) 'source_type': sourceType,
      if (sizeLabel != null) 'size_label': sizeLabel,
      if (indexed != null) 'indexed': indexed,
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
    Value<int>? rowid,
  }) {
    return AgentKnowledgeFilesCompanion(
      id: id ?? this.id,
      agentId: agentId ?? this.agentId,
      name: name ?? this.name,
      sourceType: sourceType ?? this.sourceType,
      sizeLabel: sizeLabel ?? this.sizeLabel,
      indexed: indexed ?? this.indexed,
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
    localPath,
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
    if (data.containsKey('local_path')) {
      context.handle(
        _localPathMeta,
        localPath.isAcceptableOrUnknown(data['local_path']!, _localPathMeta),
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
      localPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_path'],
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
  final String localPath;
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
    required this.localPath,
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
    map['local_path'] = Variable<String>(localPath);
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
      localPath: Value(localPath),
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
      localPath: serializer.fromJson<String>(json['localPath']),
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
      'localPath': serializer.toJson<String>(localPath),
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
    String? localPath,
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
    localPath: localPath ?? this.localPath,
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
      localPath: data.localPath.present ? data.localPath.value : this.localPath,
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
          ..write('localPath: $localPath, ')
          ..write('sizeBytes: $sizeBytes, ')
          ..write('checksumSha256: $checksumSha256, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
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
    localPath,
    sizeBytes,
    checksumSha256,
    createdAt,
  );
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
          other.localPath == this.localPath &&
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
  final Value<String> localPath;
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
    this.localPath = const Value.absent(),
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
    this.localPath = const Value.absent(),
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
    Expression<String>? localPath,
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
      if (localPath != null) 'local_path': localPath,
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
    Value<String>? localPath,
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
      localPath: localPath ?? this.localPath,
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
    if (localPath.present) {
      map['local_path'] = Variable<String>(localPath.value);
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
          ..write('localPath: $localPath, ')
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
  final int updatedAt;
  const ModelPlaygroundConvRow({
    required this.id,
    required this.workspaceId,
    required this.modelId,
    required this.title,
    required this.systemPrompt,
    required this.temperature,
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
    int? updatedAt,
  }) => ModelPlaygroundConvRow(
    id: id ?? this.id,
    workspaceId: workspaceId ?? this.workspaceId,
    modelId: modelId ?? this.modelId,
    title: title ?? this.title,
    systemPrompt: systemPrompt ?? this.systemPrompt,
    temperature: temperature ?? this.temperature,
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
  final Value<int> updatedAt;
  final Value<int> rowid;
  const ModelPlaygroundConversationsCompanion({
    this.id = const Value.absent(),
    this.workspaceId = const Value.absent(),
    this.modelId = const Value.absent(),
    this.title = const Value.absent(),
    this.systemPrompt = const Value.absent(),
    this.temperature = const Value.absent(),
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
  final int createdAt;
  const ModelPlaygroundMsgRow({
    required this.id,
    required this.conversationId,
    required this.role,
    required this.content,
    required this.modelRef,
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
      'createdAt': serializer.toJson<int>(createdAt),
    };
  }

  ModelPlaygroundMsgRow copyWith({
    String? id,
    String? conversationId,
    String? role,
    String? content,
    String? modelRef,
    int? createdAt,
  }) => ModelPlaygroundMsgRow(
    id: id ?? this.id,
    conversationId: conversationId ?? this.conversationId,
    role: role ?? this.role,
    content: content ?? this.content,
    modelRef: modelRef ?? this.modelRef,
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
      (other is ModelPlaygroundMsgRow &&
          other.id == this.id &&
          other.conversationId == this.conversationId &&
          other.role == this.role &&
          other.content == this.content &&
          other.modelRef == this.modelRef &&
          other.createdAt == this.createdAt);
}

class ModelPlaygroundMessagesCompanion
    extends UpdateCompanion<ModelPlaygroundMsgRow> {
  final Value<String> id;
  final Value<String> conversationId;
  final Value<String> role;
  final Value<String> content;
  final Value<String> modelRef;
  final Value<int> createdAt;
  final Value<int> rowid;
  const ModelPlaygroundMessagesCompanion({
    this.id = const Value.absent(),
    this.conversationId = const Value.absent(),
    this.role = const Value.absent(),
    this.content = const Value.absent(),
    this.modelRef = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ModelPlaygroundMessagesCompanion.insert({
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
  static Insertable<ModelPlaygroundMsgRow> custom({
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

  ModelPlaygroundMessagesCompanion copyWith({
    Value<String>? id,
    Value<String>? conversationId,
    Value<String>? role,
    Value<String>? content,
    Value<String>? modelRef,
    Value<int>? createdAt,
    Value<int>? rowid,
  }) {
    return ModelPlaygroundMessagesCompanion(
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
    return (StringBuffer('ModelPlaygroundMessagesCompanion(')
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
    studioPrefs,
    providerConnections,
    workspaceModels,
    modelPlaygroundConversations,
    modelPlaygroundMessages,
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
    idxProviderWs,
    idxModelWs,
    idxPgConvWs,
    idxPgMsgConv,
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
  Value<String> identityNotes,
  Value<int> rowid,
});
typedef $$AgentSoulsTableUpdateCompanionBuilder = AgentSoulsCompanion Function({
  Value<String> agentId,
  Value<String> purpose,
  Value<String> personality,
  Value<String> systemInstructions,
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
                Value<String> identityNotes = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentSoulsCompanion(
                agentId: agentId,
                purpose: purpose,
                personality: personality,
                systemInstructions: systemInstructions,
                identityNotes: identityNotes,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String agentId,
                Value<String> purpose = const Value.absent(),
                Value<String> personality = const Value.absent(),
                Value<String> systemInstructions = const Value.absent(),
                Value<String> identityNotes = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentSoulsCompanion.insert(
                agentId: agentId,
                purpose: purpose,
                personality: personality,
                systemInstructions: systemInstructions,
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
      Value<String> reasoningMode,
      Value<double> temperature,
      Value<int> maxTokens,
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
      Value<String> reasoningMode,
      Value<double> temperature,
      Value<int> maxTokens,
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

  ColumnFilters<String> get reasoningMode => $composableBuilder(
    column: $table.reasoningMode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get temperature => $composableBuilder(
    column: $table.temperature,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get maxTokens => $composableBuilder(
    column: $table.maxTokens,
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

  ColumnOrderings<String> get reasoningMode => $composableBuilder(
    column: $table.reasoningMode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get temperature => $composableBuilder(
    column: $table.temperature,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get maxTokens => $composableBuilder(
    column: $table.maxTokens,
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

  GeneratedColumn<String> get reasoningMode => $composableBuilder(
    column: $table.reasoningMode,
    builder: (column) => column,
  );

  GeneratedColumn<double> get temperature => $composableBuilder(
    column: $table.temperature,
    builder: (column) => column,
  );

  GeneratedColumn<int> get maxTokens =>
      $composableBuilder(column: $table.maxTokens, builder: (column) => column);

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
                Value<String> reasoningMode = const Value.absent(),
                Value<double> temperature = const Value.absent(),
                Value<int> maxTokens = const Value.absent(),
                Value<bool> isLocalModel = const Value.absent(),
                Value<String> apiCredentialRef = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentBrainsCompanion(
                agentId: agentId,
                provider: provider,
                modelName: modelName,
                fallbackModel: fallbackModel,
                reasoningMode: reasoningMode,
                temperature: temperature,
                maxTokens: maxTokens,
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
                Value<String> reasoningMode = const Value.absent(),
                Value<double> temperature = const Value.absent(),
                Value<int> maxTokens = const Value.absent(),
                Value<bool> isLocalModel = const Value.absent(),
                Value<String> apiCredentialRef = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentBrainsCompanion.insert(
                agentId: agentId,
                provider: provider,
                modelName: modelName,
                fallbackModel: fallbackModel,
                reasoningMode: reasoningMode,
                temperature: temperature,
                maxTokens: maxTokens,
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
                Value<int> rowid = const Value.absent(),
              }) => AgentPermissionsTableCompanion(
                agentId: agentId,
                readKnowledge: readKnowledge,
                executeTools: executeTools,
                canDelegate: canDelegate,
                canCommunicate: canCommunicate,
                allowExternalNetwork: allowExternalNetwork,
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
                Value<int> rowid = const Value.absent(),
              }) => AgentPermissionsTableCompanion.insert(
                agentId: agentId,
                readKnowledge: readKnowledge,
                executeTools: executeTools,
                canDelegate: canDelegate,
                canCommunicate: canCommunicate,
                allowExternalNetwork: allowExternalNetwork,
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
      required int createdAt,
      Value<int> rowid,
    });
typedef $$AgentMemoriesTableUpdateCompanionBuilder =
    AgentMemoriesCompanion Function({
      Value<String> id,
      Value<String> agentId,
      Value<String> title,
      Value<String> content,
      Value<String> category,
      Value<int> createdAt,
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

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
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

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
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

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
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
                Value<int> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentMemoriesCompanion(
                id: id,
                agentId: agentId,
                title: title,
                content: content,
                category: category,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String agentId,
                required String title,
                required String content,
                required String category,
                required int createdAt,
                Value<int> rowid = const Value.absent(),
              }) => AgentMemoriesCompanion.insert(
                id: id,
                agentId: agentId,
                title: title,
                content: content,
                category: category,
                createdAt: createdAt,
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
      Value<int> rowid,
    });
typedef $$AgentSkillsTableUpdateCompanionBuilder =
    AgentSkillsCompanion Function({
      Value<String> id,
      Value<String> agentId,
      Value<String> name,
      Value<String> description,
      Value<bool> enabled,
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
                Value<int> rowid = const Value.absent(),
              }) => AgentSkillsCompanion(
                id: id,
                agentId: agentId,
                name: name,
                description: description,
                enabled: enabled,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String agentId,
                required String name,
                required String description,
                Value<bool> enabled = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AgentSkillsCompanion.insert(
                id: id,
                agentId: agentId,
                name: name,
                description: description,
                enabled: enabled,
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
  Value<int> rowid,
});
typedef $$AgentToolsTableUpdateCompanionBuilder = AgentToolsCompanion Function({
  Value<String> id,
  Value<String> agentId,
  Value<String> name,
  Value<String> description,
  Value<bool> enabled,
  Value<String> permissionLevel,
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
                Value<int> rowid = const Value.absent(),
              }) => AgentToolsCompanion(
                id: id,
                agentId: agentId,
                name: name,
                description: description,
                enabled: enabled,
                permissionLevel: permissionLevel,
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
                Value<int> rowid = const Value.absent(),
              }) => AgentToolsCompanion.insert(
                id: id,
                agentId: agentId,
                name: name,
                description: description,
                enabled: enabled,
                permissionLevel: permissionLevel,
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
                Value<int> rowid = const Value.absent(),
              }) => AgentMcpServersCompanion(
                id: id,
                agentId: agentId,
                name: name,
                endpoint: endpoint,
                status: status,
                toolsSummary: toolsSummary,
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
                Value<int> rowid = const Value.absent(),
              }) => AgentMcpServersCompanion.insert(
                id: id,
                agentId: agentId,
                name: name,
                endpoint: endpoint,
                status: status,
                toolsSummary: toolsSummary,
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
                Value<int> rowid = const Value.absent(),
              }) => AgentKnowledgeFilesCompanion(
                id: id,
                agentId: agentId,
                name: name,
                sourceType: sourceType,
                sizeLabel: sizeLabel,
                indexed: indexed,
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
                Value<int> rowid = const Value.absent(),
              }) => AgentKnowledgeFilesCompanion.insert(
                id: id,
                agentId: agentId,
                name: name,
                sourceType: sourceType,
                sizeLabel: sizeLabel,
                indexed: indexed,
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
      Value<String> localPath,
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
      Value<String> localPath,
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

  ColumnFilters<String> get localPath => $composableBuilder(
    column: $table.localPath,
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

  ColumnOrderings<String> get localPath => $composableBuilder(
    column: $table.localPath,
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

  GeneratedColumn<String> get localPath =>
      $composableBuilder(column: $table.localPath, builder: (column) => column);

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
                Value<String> localPath = const Value.absent(),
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
                localPath: localPath,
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
                Value<String> localPath = const Value.absent(),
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
                localPath: localPath,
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
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ModelPlaygroundConversationsCompanion(
                id: id,
                workspaceId: workspaceId,
                modelId: modelId,
                title: title,
                systemPrompt: systemPrompt,
                temperature: temperature,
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
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ModelPlaygroundConversationsCompanion.insert(
                id: id,
                workspaceId: workspaceId,
                modelId: modelId,
                title: title,
                systemPrompt: systemPrompt,
                temperature: temperature,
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
                Value<int> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ModelPlaygroundMessagesCompanion(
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
                Value<String> modelRef = const Value.absent(),
                required int createdAt,
                Value<int> rowid = const Value.absent(),
              }) => ModelPlaygroundMessagesCompanion.insert(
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
}
