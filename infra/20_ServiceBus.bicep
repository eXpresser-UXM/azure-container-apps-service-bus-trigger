@description('Application Name Prefix')
@minLength(1)
@maxLength(17)
param appName string
@description('Environment Name (e.g., local, dev, prod)')
@minLength(1)
@maxLength(5)
param environment string

resource serviceBusNamespace 'Microsoft.ServiceBus/namespaces@2024-01-01' = {
  name: 'sbns-${appName}-${environment}'
  location: resourceGroup().location
  sku: {
    name: 'Basic'
    tier: 'Basic'
  }
  properties: {
    premiumMessagingPartitions: 0
    minimumTlsVersion: '1.2'
    publicNetworkAccess: 'Enabled'
    disableLocalAuth: false
    zoneRedundant: true
  }
  tags: {
    environment: environment
  }
}

resource serviceBusQueue 'Microsoft.ServiceBus/namespaces/queues@2024-01-01' = {
  name: 'queue'
  parent: serviceBusNamespace
  properties: {
    lockDuration: 'PT3M'
    defaultMessageTimeToLive: 'P14D'
    maxSizeInMegabytes: 1024
    duplicateDetectionHistoryTimeWindow: 'PT10M'
    maxDeliveryCount: 10
  }
}

output namespaceName string = serviceBusNamespace.name
output queueName string = serviceBusQueue.name
output serviceBusEndpoint string = serviceBusNamespace.properties.serviceBusEndpoint
