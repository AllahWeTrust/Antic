// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'workspace.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_Workspace _$WorkspaceFromJson(Map<String, dynamic> json) => _Workspace(
  id: json['id'] as String,
  name: json['name'] as String,
  description: json['description'] as String?,
  deployment: $enumDecode(_$DeploymentTypeEnumMap, json['deployment']),
  location: json['location'] as String,
  status: $enumDecode(_$ConnectionStatusEnumMap, json['status']),
  createdAt: DateTime.parse(json['createdAt'] as String),
  lastUsedAt: DateTime.parse(json['lastUsedAt'] as String),
  isDemo: json['isDemo'] as bool? ?? false,
);

Map<String, dynamic> _$WorkspaceToJson(_Workspace instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'description': instance.description,
      'deployment': _$DeploymentTypeEnumMap[instance.deployment]!,
      'location': instance.location,
      'status': _$ConnectionStatusEnumMap[instance.status]!,
      'createdAt': instance.createdAt.toIso8601String(),
      'lastUsedAt': instance.lastUsedAt.toIso8601String(),
      'isDemo': instance.isDemo,
    };

const _$DeploymentTypeEnumMap = {
  DeploymentType.local: 'local',
  DeploymentType.cloud: 'cloud',
  DeploymentType.custom: 'custom',
};

const _$ConnectionStatusEnumMap = {
  ConnectionStatus.ready: 'ready',
  ConnectionStatus.missing: 'missing',
  ConnectionStatus.notVerified: 'notVerified',
  ConnectionStatus.online: 'online',
  ConnectionStatus.unreachable: 'unreachable',
  ConnectionStatus.unauthorized: 'unauthorized',
};
