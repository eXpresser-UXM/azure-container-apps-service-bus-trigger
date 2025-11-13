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

@description('Registry Server Host')
param registryServer string = 'mcr.microsoft.com'
@description('Registry User Name')
param registryUserName string

@description('Container Image Name')
param containerImageName string
@description('Container Image Tag')
param containerImageTag string

@description('Service Bus Namespace Name')
param serviceBusNamespaceName string

@description('Container App Job Managed Identity Name')
param containerAppJobIdentityName string

resource keyVault 'Microsoft.KeyVault/vaults@2025-05-01' existing = {
  name: keyVaultName
}
resource containerAppJobIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' existing = {
  name: containerAppJobIdentityName
}

resource containerAppEnv 'Microsoft.App/managedEnvironments@2025-01-01' = {
  name: 'cae-${appName}-${environment}'
  location: resourceGroup().location
  properties: {
    zoneRedundant: false
    workloadProfiles: [
      {
        workloadProfileType: 'Consumption'
        name: 'Consumption'
      }
    ]
    peerAuthentication: {
      mtls: {
        enabled: false
      }
    }
    peerTrafficConfiguration: {
      encryption: {
        enabled: false
      }
    }
  }
  tags: {
    environment: environment
  }
}

resource containerAppJob 'Microsoft.App/jobs@2025-01-01' = {
  name: 'caj-${appName}-${environment}'
  location: resourceGroup().location
  identity: {
    type: 'UserAssigned'
    userAssignedIdentities: {
      '${containerAppJobIdentity.id}': {}
    }
  }
  properties: {
    environmentId: containerAppEnv.id
    configuration: {
      secrets: [
        {
          name: 'applicationinsights-connection-string'
          identity: containerAppJobIdentity.id
          keyVaultUrl: '${keyVault.properties.vaultUri}secrets/APPLICATIONINSIGHTS-CONNECTION-STRING'
        }
        {
          name: 'registry-secret'
          identity: containerAppJobIdentity.id
          keyVaultUrl: '${keyVault.properties.vaultUri}secrets/REGISTRY-SECRET'
        }
      ]
      registries: [
        {
          server: registryServer
          username: registryUserName
          passwordSecretRef: 'registry-secret'
        }
      ]
      replicaTimeout: 300
      replicaRetryLimit: 0
      triggerType: 'Event'
      eventTriggerConfig: {
        parallelism: 1
        scale: {
          maxExecutions: 5
          minExecutions: 0
          pollingInterval: 30
          rules: [
            {
              name: 'service-bus-rule'
              // From: https://keda.sh/docs/2.18/scalers/azure-service-bus/
              type: 'azure-servicebus'
              identity: containerAppJobIdentity.id
              metadata: {
                messageCount: '5'
                queueName: 'queue'
                namespace: serviceBusNamespaceName
              }
            }
          ]
        }        
      }
    }
    template: {
      containers: [
        {
          image: '${registryServer}/${containerImageName}:${containerImageTag}'
          env: [
            {
              name: 'AzureWebJobsStorage__accountName'
              value: storageAccountName
            }
            {
              name: 'AzureWebJobsStorage__credential'
              value: 'managedidentity'
            }
            {
              name: 'AzureWebJobsStorage__clientId'
              value: containerAppJobIdentity.properties.clientId
            }
            {
              name: 'AzureWebJobsServiceBusConnection__fullyQualifiedNamespace'
              value: '${serviceBusNamespaceName}.servicebus.windows.net'
            }
            {
              name: 'AzureWebJobsServiceBusConnection__credential'
              value: 'managedidentity'
            }
            {
              name: 'AzureWebJobsServiceBusConnection__clientId'
              value: containerAppJobIdentity.properties.clientId
            }
            {
              name: 'APPLICATIONINSIGHTS_CONNECTION_STRING'
              secretRef: 'applicationinsights-connection-string'
            }
          ]
          name: '${appName}-worker'
          resources: {
            cpu: json('0.5')
            memory: '1.0Gi'
          }
        }
      ]
    }
  }
  tags: {
    environment: environment
  }
}

output containerAppJobName string = containerAppJob.name
output containerAppEnvName string = containerAppEnv.name
