using '../main.bicep'

param appName = 'appnameprefix' // FIX ME, alphabet and numbers only, 1-17 characters
param environment = 'dev' // FIX ME, alphabet and numbers only, 1-5 characters

param registryServer = 'registry.hub.docker.com' // FIX ME IF YOU NEED
param registryUserName = '' // FILL ME
param registrySecret = '' // FILL ME

param containerImageName = '<your-dockerhub-username>/<repository-name>' // FIX ME
param containerImageTag = 'latest'
