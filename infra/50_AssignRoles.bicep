@description('Application Name Prefix')
@minLength(1)
@maxLength(17)
param appName string
@description('Environment Name (e.g., local, dev, prod)')
@minLength(1)
@maxLength(5)
param environment string

@description('Storage Account Resource Name')
param storageAccountName string
@description('KeyVault Resource Name')
param keyVaultName string
@description('Service Bus Namespace Name')
param serviceBusNamespaceName string

resource storageAccount 'Microsoft.Storage/storageAccounts@2025-01-01' existing = {
  name: storageAccountName
}
resource keyVault 'Microsoft.KeyVault/vaults@2025-05-01' existing = {
  name: keyVaultName
}
resource serviceBusNamespace 'Microsoft.ServiceBus/namespaces@2024-01-01' existing = {
  name: serviceBusNamespaceName
}

resource containerAppJobIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' = {
  location: resourceGroup().location
  name: 'id-caj-${appName}-${environment}'
  tags: {
    environment: environment
  }
}

// Key Vault Secrets User
var secretReaderRoleDefinitionId = subscriptionResourceId(
  'Microsoft.Authorization/roleDefinitions',
  '4633458b-17de-408a-b874-0445c86b69e6'
)

resource secretReaderAccess 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(subscription().id, containerAppJobIdentity.name, secretReaderRoleDefinitionId)
  scope: keyVault
  properties: {
    roleDefinitionId: secretReaderRoleDefinitionId
    principalId: containerAppJobIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

// Service Bus Data Receiver
var serviceBusDataReceiverRoleDefinitionId = subscriptionResourceId(
  'Microsoft.Authorization/roleDefinitions',
  '4f6d3b9b-027b-4f4c-9142-0e5a2a2247e0'
)

resource serviceBusDataReceiverAccess 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(subscription().id, containerAppJobIdentity.name, serviceBusDataReceiverRoleDefinitionId)
  scope: serviceBusNamespace
  properties: {
    roleDefinitionId: serviceBusDataReceiverRoleDefinitionId
    principalId: containerAppJobIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

// Storage Blob Data Owner
var storageBlobDataOwnerRoleDefinitionId = subscriptionResourceId(
  'Microsoft.Authorization/roleDefinitions',
  'b7e6dc6d-f1e8-4753-8033-0f276bb0955b'
)

resource storageBlobDataOwnerAccess 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(subscription().id, containerAppJobIdentity.name, storageBlobDataOwnerRoleDefinitionId)
  scope: storageAccount
  properties: {
    roleDefinitionId: storageBlobDataOwnerRoleDefinitionId
    principalId: containerAppJobIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

output containerAppJobIdentityId string = containerAppJobIdentity.id
output containerAppJobIdentityName string = containerAppJobIdentity.name
