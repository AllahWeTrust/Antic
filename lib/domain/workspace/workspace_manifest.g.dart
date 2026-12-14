// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'workspace_manifest.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

_WorkspaceManifest _$WorkspaceManifestFromJson(Map<String, dynamic> json) =>
    _WorkspaceManifest(
      format: json['format'] as String? ?? WorkspaceManifest.formatId,
      schemaVersion:
          (json['schemaVersion'] as num?)?.toInt() ??
          WorkspaceManifest.currentSchemaVersion,
      id: json['id'] as String,
      name: json['name'] as String,
      description: json['description'] as String?,
      deployment: $enumDecode(_$DeploymentTypeEnumMap, json['deployment']),
      createdAt: DateTime.parse(json['createdAt'] as String),
    );

Map<String, dynamic> _$WorkspaceManifestToJson(_WorkspaceManifest instance) =>
    <String, dynamic>{
      'format': instance.format,
      'schemaVersion': instance.schemaVersion,
      'id': instance.id,
      'name': instance.name,
      'description': instance.description,
      'deployment': _$DeploymentTypeEnumMap[instance.deployment]!,
      'createdAt': instance.createdAt.toIso8601String(),
    };

const _$DeploymentTypeEnumMap = {
  DeploymentType.local: 'local',
  DeploymentType.cloud: 'cloud',
  DeploymentType.custom: 'custom',
};
