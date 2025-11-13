# Azure Service Bus トリガーによって起動する Azure Container Apps Jobs コンテナバッチ

## 概要

Azure クラウドネイティブかつ、低コスト（ほぼ実行時のみ課金）で作成できる、Dockerコンテナバッチジョブです。
![infra.png](docs/infra.png)

ポイントとしては以下の通りです。

* 費用面
  * コンテナイメージは Docker Hub にプッシュします。[1リポジトリであれば無料](https://www.docker.com/ja-jp/pricing/)です。 \
      [Azure Container Registry](https://azure.microsoft.com/ja-jp/pricing/details/container-registry/) だと最低でも日額25円ほどかかり、月750～800円ほどかかります。
  * メッセージトリガーとして、Serivce Bus の Basic プランを使用します。 \
      機能がかなり限定されるものの、ランニングコストは不要で、[100万リクエストあたり7円](https://azure.microsoft.com/ja-jp/pricing/details/service-bus/#pricing)という、低価格で利用できます。
  * コンテナの実行環境として、Azure Container Apps Jobsを使用します。 \
      Service Bus にキューイングされたメッセージ数に応じてレプリカの数を調整しますので、メッセージが1通もない時はレプリカ数を0にすることができます。アイドル時のランニングコストをなくし、ほぼ[従量課金プランの無料利用枠に収める](https://azure.microsoft.com/ja-jp/pricing/details/container-apps/)運用が可能です。
* セキュリティ面
  * Service Bus と Container Apps Jobs 間の認証はシステム割り当てマネージドIDによるRBAC (ロールベースアクセス制御) を用いることで、接続文字列が漏洩する可能性を排除します。
  * Docker Hub との通信については、ユーザーIDと Personal access token を使って認証を行います。Personal access token は Key Vault でシークレットとして安全に管理します。 Container Apps Jobs からはシステム割り当てマネージドIDによる RBAC で認証し、シークレットにアクセスします。
  * オプションとして、[サービスエンドポイント](https://learn.microsoft.com/ja-jp/azure/virtual-network/virtual-network-service-endpoints-overview) や [プライベートエンドポイント](https://learn.microsoft.com/ja-jp/azure/private-link/private-endpoint-overview) を用いることで、Azure サービス間の通信を閉域化することも可能です。ただし、その場合は Service Bus のサービスレベルを引き上げる必要があります。
* その他
  * ログ記録用として、Application Insights と Log Analytics ワークスペースを構築します。
  * Docker コンテナのベースイメージに、.NET 8.0 ベースの Azure Function ランタイムを使用します。 \
    起動状態の管理などに必要なため、Azure Functions ランタイムが内部で使う既定のストレージとして、ストレージアカウントを1つ用意します。もちろん、RBACによる認証を行ってアクセスします。

## 構築手順

### 1. Docker Hub にイメージをプッシュします

1. `docker` コマンドが使用できる状態に環境を整備します。 \
  例えば: Windows の場合は [Get started with Docker remote containers on WSL 2](https://learn.microsoft.com/ja-jp/windows/wsl/tutorials/wsl-containers) を参考にしてください。
2. Docker Hub アカウントを作成し、プライベートリポジトリを作成します。
3. 以下のコマンドを実行し、Docker Hub プライベートリポジトリにイメージをプッシュします。
    > cd function \
    > docker login \
    > docker build . -t \<your-docker-hub-username\>\<repository-name\>:\<tag-name\> \
    > docker push \<your-docker-hub-username\>\<repository-name\>:\<tag-name\> \

### 2. Docker Hub のパーソナルアクセストークンを生成します

1. Docker Hub の "Account settings" にアクセスし、左メニューから "Personal access tokens" を押下します。
2. "Generate new token" を押下します。
3. Access permissions を "Read-only" 以降にし、アクセストークンの説明やExpiration date を任意に入力して、"Generate" を押下します。
4. 生成された Personal access token をコピーします。(この後の環境構築に使用します。)

### 3. Azure にリソースを構築します

1. リソースの作成権限およびロール制御管理者権限を持つ有効な Azure サブスクリプションを用意します。
1. [Azure CLI](https://learn.microsoft.com/ja-jp/cli/azure/install-azure-cli?view=azure-cli-latest) をインストールし、Bicep によるデプロイが実行できる状態にします。
1. `infra/params/base.bicepparam` をコピーし、同一ディレクトリに別名として保存します。
1. 以下の表に従い、各キーの値を編集します
    | 変数名 | 説明 | 注意事項 |
    |---|---|---|
    | appName | アプリ名称 | [Naming rules](https://learn.microsoft.com/ja-jp/azure/azure-resource-manager/management/resource-name-rules) に従い、英数字のみ、17字以内 |
    | environment | 環境名称 | `dev`, `prod` 等。[Naming rules](https://learn.microsoft.com/ja-jp/azure/azure-resource-manager/management/resource-name-rules) に従い、英数字のみ、5文字以内 |
    | registryServer | レジストリサーバー名 | Docker Hub (Published): `docker.io`<br /> Docker Hub (Private): `registry.hub.docker.com` |
    | registryUserName | Docker Hub ユーザー名 |  |
    | registrySecret | Docker Hub シークレット | 第2項で取得した Personal access token |
    | containerImageName | コンテナイメージ名 | 第1項で作成したコンテナイメージ名 |
    | containerImageTag | コンテナタグ名 | 第1項でプッシュしたタグ名 |
1. Azure Portal 等で、環境を構築するリソースグループを作成します。
1. 以下のコマンドを実行し、Bicepで定義された環境を構築します。
    > az login \
    > az deployment group create --resource-group \<resource-group-name\> --parameters .\infra\params\<bicep-file-name>.bicepparam

### 4. 動作確認

1. Azure Portal にアクセスし、作成した Service Bus `sbns-<app-name>-<environment>` のリソースを選択します。
2. "エンティティ" → "キュー" を選択し、作成されたキュー名 "queue" を選択します。
3. "Service Bus エクスプローラー" を選択し、"メッセージの送信" を押下し、任意のメッセージ本文を入力し、メッセージを送信します。
4. 数分待機して、キュー内のメッセージが0件となり、正しく処理されたことを確認します。
5. 作成した Application Insights `appi-<app-name>-<environment>` のリソースを開きます。
6. "調査" → "検索" を選択し、直近のログを取得します。
7. 送信したメッセージの内容が Trace ログとして出力されていることを確認します。

## カスタマイズ

* `function/ServiceBusReceivedMessageFunctions.cs` にメインのプログラムを実装しています。  \
  あなたの要件に基づいたプログラムをそちらでカスタマイズしてください。
* Service Bus 以外のトリガーを使用する際は、プログラム修正に加えて、Container Apps Job のスケールルールを追加/修正する必要があります。スケールルールを修正しないと、レプリカが立ち上がりません。 \
  `infra/60_ContainerApps.bicep` 内の `eventTriggerConfig` 内を修正してください。 \
  参考: [Azure Container Apps でスケーリング ルールを設定する](https://learn.microsoft.com/ja-jp/azure/container-apps/scale-app?pivots=container-apps-bicep)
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
  ```

## 参考記事

[Azure Container Apps Jobs を使ってコンテナバッチを超安価で構築する - Qiita](https://qiita.com/eXpresser/items/d35ac690ba9e02b44d05)
