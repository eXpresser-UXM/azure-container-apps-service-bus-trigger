@description('Application Name Prefix')
@minLength(1)
@maxLength(17)
param appName string
@description('Environment Name (e.g., local, dev, prod)')
@minLength(1)
@maxLength(5)
param environment string

@description('Registry Server Host')
param registryServer string = 'mcr.microsoft.com'
@description('Registry User Name (Docker Hub ID)')
param registryUserName string
@description('Registry Secret Password (Docker Hub PAT)')
@secure()
param registrySecret string

@description('Container Image Name')
param containerImageName string
@description('Container Image Tag')
param containerImageTag string


// 1. Create a Storage Account used as AzureWebJobsStorage
module storage '10_StorageAccount.bicep' = {
  name: 'storageAccount'
  params: {
    environment: environment
    appName: appName
  }
}
// 2. Create Service Bus namespace and queue
module serviceBus '20_ServiceBus.bicep' = {
  name: 'serviceBus'
  params: {
    environment: environment
    appName: appName
  }
}

// 3. Create Log Analytics Workspace and Application Insights
module log '30_Log.bicep' = {
  name: 'log'
  params: {
    environment: environment
    appName: appName
  }
}

// 4. Create Key Vault
module keyVault '40_KeyVault.bicep' = {
  name: 'keyvault'
  params: {
    environment: environment
    appName: appName
    applicationInsightsName: log.outputs.applicationInsightsName
    registrySecretValue: registrySecret
  }
}

// 5. Assign Roles to User Assigned Managed Identity
module assignRoles '50_AssignRoles.bicep' = {
  name: 'assignRoles'
  params: {
    environment: environment
    appName: appName
    storageAccountName: storage.outputs.storageAccountName
    keyVaultName: keyVault.outputs.keyVaultName
    serviceBusNamespaceName: serviceBus.outputs.namespaceName
  }
}

// 6. Create Container Apps Environment and Container Apps Job
module ContainerApps '60_ContainerApps.bicep' = {
  name: 'containerApps'
  params: {
    environment: environment
    appName: appName
    containerAppJobIdentityName: assignRoles.outputs.containerAppJobIdentityName
    storageAccountName: storage.outputs.storageAccountName
    keyVaultName: keyVault.outputs.keyVaultName
    registryServer: registryServer
    registryUserName: registryUserName
    containerImageName: containerImageName
    containerImageTag: containerImageTag
    serviceBusNamespaceName: serviceBus.outputs.namespaceName
  }
}
