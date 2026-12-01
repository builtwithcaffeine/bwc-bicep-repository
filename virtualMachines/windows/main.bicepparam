using './main.bicep'

param customerName = 'bwc'
param location = 'westeurope'
param locationShortCode = 'weu'
param environment = 'dev'
param enableNatGatewayDeployment = false

param virtualNetworkAddressPrefixes = [
  '10.2.0.0/24'
]
param azureBastionSubnetAddressPrefix = '10.2.0.0/26'
param computeSubnetAddressPrefix = '10.2.0.64/26'
param virtualNetworkDnsServers = []

param bastionSkuName = 'Developer'
param virtualMachineName = 'vm-windows-01'
param adminUsername = 'ladm_bwcadmin'
param adminPassword = ''
