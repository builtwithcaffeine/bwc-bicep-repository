using './main.bicep'

param customerName = 'bwc1'
param location = 'westeurope'
param locationShortCode = 'weu'
param environment = 'dev'
param enableNatGatewayDeployment = false

param virtualNetworkAddressPrefixes = [
  '10.2.0.0/24'
]
param azureBastionSubnetAddressPrefix = '10.2.0.0/26'
param computeSubnetAddressPrefix = '10.2.0.64/26'
param virtualNetworkDnsServers = [
  '10.1.0.4'
  '10.1.0.5'
]

param bastionSkuName = 'Basic'
param virtualMachineName = 'vm-${customerName}-aads'
param adminUsername = 'ladm_bwcadmin'
param adminPassword = ''
