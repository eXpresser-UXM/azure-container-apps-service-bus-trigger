@description('Application Name Prefix')
@minLength(1)
@maxLength(17)
param appName string
@description('Environment Name (e.g., local, dev, prod)')
@minLength(1)
@maxLength(5)
param environment string

@description('Application Insights Resource Name')
param applicationInsightsName string
@description('Registry Secret Password')
@secure()
param registrySecretValue string

resource applicationInsights 'Microsoft.Insights/components@2020-02-02' existing = {
  name: applicationInsightsName
}

resource keyVault 'Microsoft.KeyVault/vaults@2025-05-01' = {
  name: 'kv-${appName}-${environment}'
  location: resourceGroup().location
  properties: {
    sku: {
      name: 'standard'
      family: 'A'
    }
    tenantId: subscription().tenantId
    accessPolicies: []
    enableRbacAuthorization: true
    enableSoftDelete: true
    softDeleteRetentionInDays: 90
  }
  tags: {
    environment: environment
  }

  resource applicationInsightsConnectionStringSecret 'secrets@2025-05-01' = {
    name: 'APPLICATIONINSIGHTS-CONNECTION-STRING'
    properties: {
      value: applicationInsights.properties.ConnectionString
    }
  }

  resource registrySecret 'secrets@2025-05-01' = {
    name: 'REGISTRY-SECRET'
    properties: {
      value: registrySecretValue
    }
  }
}

output keyVaultName string = keyVault.name
output keyVaultUri string = keyVault.properties.vaultUri
