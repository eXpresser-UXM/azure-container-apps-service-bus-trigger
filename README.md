# Azure Container Apps Jobs Container Batch Triggered by Azure Service Bus

## Overview

This is a Docker container batch job that can be built in a cloud-native, low-cost way on Azure (charging is almost only at execution time).
![infra.png](docs/infra.png)

Key points are as follows.

* Cost
  * Container images are pushed to Docker Hub. [Only one private repository is free](https://www.docker.com/en-us/pricing/). \
    Using [Azure Container Registry](https://azure.microsoft.com/en-us/pricing/details/container-registry/) would cost at least about JPY 25 per day, around JPY 750–800 per month.
  * For the message trigger, the Service Bus Basic tier is used. \
    Although features are quite limited, there is no running cost, and it can be used at a low price — [around USD 0.05 per 1,000,000 requests](https://azure.microsoft.com/en-us/pricing/details/service-bus/#pricing).
  * The container runtime environment uses Azure Container Apps Jobs. \
    Replica counts are adjusted according to the number of messages queued in Service Bus, so when there are no messages the replica count can be set to 0. This eliminates idle running costs and makes it possible to operate almost entirely within the [consumption-plan free quota](https://azure.microsoft.com/en-us/pricing/details/container-apps/).
* Security
  * Authentication between Service Bus and Container Apps Jobs uses system-assigned Managed Identity with RBAC (role-based access control) to eliminate the risk of connection string leakage.
  * Communication with Docker Hub is authenticated using a user ID and a Personal Access Token. The Personal Access Token is securely stored in Key Vault as a secret. Container Apps Jobs will authenticate using system-assigned Managed Identity RBAC to access the secret.
  * Optionally, you can use [service endpoints](https://learn.microsoft.com/en-us/azure/virtual-network/virtual-network-service-endpoints-overview) or [private endpoints](https://learn.microsoft.com/en-us/azure/private-link/private-endpoint-overview) to lock down traffic between Azure services. Note that doing so will require raising the Service Bus service tier.
* Other
  * Application Insights and a Log Analytics workspace are built for logging.
  * The Docker container base image uses the .NET 8.0-based Azure Functions runtime. \
    Because management of runtime state is required, a storage account is provided as the default storage that the Azure Functions runtime uses internally. Access to it is via RBAC authentication.

## Deployment Steps

### 1. Push the image to Docker Hub

1. Prepare an environment where the `docker` command is usable. \
   For example, on Windows follow [Get started with Docker remote containers on WSL 2](https://learn.microsoft.com/en-us/windows/wsl/tutorials/wsl-containers).
2. Create a Docker Hub account and create a private repository.
3. Run the following commands to push the image to your Docker Hub private repository:
    > cd function \
    > docker login \
    > docker build . -t <your-docker-hub-username><repository-name>:<tag-name> \
    > docker push <your-docker-hub-username><repository-name>:<tag-name> \

### 2. Generate a Docker Hub personal access token

1. Go to Docker Hub "Account settings", then press "Personal access tokens" from the left menu.
2. Click "Generate new token".
3. Set Access permissions to "Read-only" or appropriate level, optionally fill in a description and an expiration date, then click "Generate".
4. Copy the generated Personal access token. (You will use it during the environment setup.)

### 3. Provision resources on Azure

1. Prepare an active Azure subscription that has permissions to create resources and has role assignment administrator privileges.
2. Install the [Azure CLI](https://learn.microsoft.com/en-us/cli/azure/install-azure-cli?view=azure-cli-latest) and ensure you can deploy using Bicep.
3. Copy `infra/params/base.bicepparam` and save it under the same directory with a different name.
4. Edit the values for each key according to the table below:
    | Variable name | Description | Notes |
    |---|---|---|
    | appName | Application name | Follow [Naming rules](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/resource-name-rules): alphanumeric only, up to 17 characters |
    | environment | Environment name | e.g., `dev`, `prod`. Follow [Naming rules](https://learn.microsoft.com/en-us/azure/azure-resource-manager/management/resource-name-rules): alphanumeric only, up to 5 characters |
    | registryServer | Registry server name | Docker Hub (Published): `docker.io`<br /> Docker Hub (Private): `registry.hub.docker.com` |
    | registryUserName | Docker Hub username |  |
    | registrySecret | Docker Hub secret | The Personal access token obtained in Step 2 |
    | containerImageName | Container image name | The container image name created in Step 1 |
    | containerImageTag | Container image tag | The tag pushed in Step 1 |
5. Create the resource group that will host the environment (via Azure Portal, etc.).
6. Run the following commands to deploy the environment defined by the Bicep templates:
    > az login \
    > az deployment group create --resource-group \<resource-group-name\> --parameters ./infra/params/\<bicep-file-name\>.bicepparam

### 4. Verification

1. Go to the Azure Portal and select the created Service Bus resource `sbns-<app-name>-<environment>`.
2. Choose "Entities" → "Queues" and select the created queue named "queue".
3. Open "Service Bus Explorer", click "Send message", enter an arbitrary message body, and send the message.
4. Wait a few minutes and verify that the number of messages in the queue becomes 0, confirming it was processed correctly.
5. Open the created Application Insights resource `appi-<app-name>-<environment>`.
6. Choose "Investigate" → "Search" to retrieve recent logs.
7. Confirm that the message you sent appears in the Trace logs.

## Customization

* The main program is implemented in `function/ServiceBusReceivedMessageFunctions.cs`. \
  Customize the program there according to your requirements.
* If you use triggers other than Service Bus, you will need to modify the program and add/modify the Container Apps Job scaling rules. Without updating the scaling rules, replicas will not start. \
  Edit the `eventTriggerConfig` in `infra/60_ContainerApps.bicep`. \
  See: [Set scaling rules in Azure Container Apps](https://learn.microsoft.com/en-us/azure/container-apps/scale-app?pivots=container-apps-bicep)
  ``` bicep:infra/60_ContainerApps.bicep
  resource containerAppJob 'Microsoft.App/jobs@2025-01-01' = {
    name: 'caj-${appName}-${environment}'
    location: resourceGroup().location
    identity: {
      type: 'SystemAssigned'
    }
    properties: {
      environmentId: containerAppEnv.id
      configuration: {
        secrets: [
          // Omit
        ]
        registries: [
          // Omit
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
              // **Add or Modify here.**
              {
                name: 'service-bus-rule'
                // From: https://keda.sh/docs/2.18/scalers/azure-service-bus/
                type: 'azure-servicebus'
                identity: 'system'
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
      // Omit
    }
  }
  ```

## See also

[Azure Container Apps Jobs を使ってコンテナバッチを超安価で構築する - Qiita (Japanese)](https://qiita.com/eXpresser/items/d35ac690ba9e02b44d05)