// EuroEst — root Bicep template (Phase 2 placeholder).
//
// Real modules land in Phase 10 (Bicep + CI/CD). This file exists to reserve
// the module composition point; do not deploy yet.

targetScope = 'resourceGroup'

@description('Deployment environment: dev or prod')
@allowed([
  'dev'
  'prod'
])
param environment string = 'dev'

@description('Azure region')
param location string = resourceGroup().location

@description('Base name used for all resources; suffixed with environment')
param baseName string = 'euroest'

var namePrefix = '${baseName}-${environment}'

// Placeholder output so bicep parses; real resources come in Phase 10.
output namePrefix string = namePrefix
output location string = location
