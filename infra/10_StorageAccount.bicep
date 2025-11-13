@description('Application Name Prefix')
@minLength(1)
@maxLength(17)
param appName string
@description('Environment Name (e.g., local, dev, prod)')
@minLength(1)
@maxLength(5)
param environment string

resource storageAccount 'Microsoft.Storage/storageAccounts@2025-01-01' = {
  name: 'st${appName}${toLower(environment)}'
  location: resourceGroup().location
  sku: {
    name: 'Standard_LRS'
  }
  kind: 'StorageV2'
  properties: {
    accessTier: 'Hot'
  }
  tags: {
    environment: environment
  }
}
resource blobService 'Microsoft.Storage/storageAccounts/blobServices@2025-01-01' = {
  name: 'default'
  parent: storageAccount
  properties: {}
}
resource queueService 'Microsoft.Storage/storageAccounts/queueServices@2025-01-01' = {
  name: 'default'
  parent: storageAccount
  properties: {}
}
resource tableService 'Microsoft.Storage/storageAccounts/tableServices@2025-01-01' = {
  name: 'default'
  parent: storageAccount
  properties: {}
}

output storageAccountName string = storageAccount.name
