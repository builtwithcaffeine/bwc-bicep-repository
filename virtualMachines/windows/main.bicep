targetScope = 'subscription'

//
// Types
//

type environmentType = 'dev' | 'acc' | 'prod'

type bastionSkuType = 'Developer' | 'Basic' | 'Standard' | 'Premium'

type subnetType = {
  name: string
  addressPrefix: string
  networkSecurityGroupResourceId: string?
  routeTableResourceId: string?
  natGatewayResourceId: string?
  defaultOutboundAccess: bool?
}

type virtualNetworkType = {
  addressPrefixes: string[]
  subnets: subnetType[]
  dnsServers: string[]
}

type bastionHostType = {
  virtualNetworkResourceId: string
  skuName: bastionSkuType
}

//
// Parameters
//

@description('Customer Name')
param customerName string = 'bwc1'

@description('Azure Location')
param location string = 'westeurope'

@description('Azure Location - Short Code Suffix')
param locationShortCode string = 'weu'

@description('Environment Type')
param environment environmentType = 'dev'

@description('Enable or disable NAT Gateway deployment')
param enableNatGatewayDeployment bool = false

//
// Resource Names
//

var resourceGroupName = 'rg-x-${customerName}-compute-${environment}-${locationShortCode}'

var natGatewayName = 'ng-${customerName}-compute-${environment}-${locationShortCode}'

var routeTableName = 'rt-${customerName}-compute-${environment}-${locationShortCode}'

var networkSecurityGroupName = 'nsg-${customerName}-compute-${environment}-${locationShortCode}'

var virtualNetworkName = 'vnet-${customerName}-compute-${environment}-${locationShortCode}'

var bastionHostName = 'bas-${customerName}-bastion-${environment}'

//
// Resource Variables and Values
//

//
// Azure NAT Gateway Settings
//

var natGatewaySettings = {
  availabilityZone: -1
  natGatewaySku: 'StandardV2'
  publicIPAddresses: [
    {
      name: '${natGatewayName}-pip'
      skuName: 'StandardV2'
      publicIPAllocationMethod: 'Static'
    }
  ]
}

//
// Virtual Network Settings
//

@description('Virtual Network Address Prefixes')
param virtualNetworkAddressPrefixes array = [
  '10.2.0.0/24'
]

@description('Azure Bastion Subnet Address Prefix')
param azureBastionSubnetAddressPrefix string = '10.2.0.0/26'

@description('Compute Subnet Address Prefix')
param computeSubnetAddressPrefix string = '10.2.0.64/26'

var virtualNetworkSettings virtualNetworkType = {
  addressPrefixes: virtualNetworkAddressPrefixes
  subnets: [
    {
      name: 'AzureBastionSubnet'
      addressPrefix: azureBastionSubnetAddressPrefix
    }
    {
      name: 'snet-compute'
      addressPrefix: computeSubnetAddressPrefix
      networkSecurityGroupResourceId: createNetworkSecurityGroup.outputs.resourceId
      routeTableResourceId: createRouteTable.outputs.resourceId
      defaultOutboundAccess: false
      natGatewayResourceId: enableNatGatewayDeployment ? createNatGateway!.outputs.resourceId : ''
    }
  ]
  dnsServers: []
}

//
// Bastion Host Settings
//

param bastionSkuName bastionSkuType = 'Developer'

var bastionHostSettings bastionHostType = {
  virtualNetworkResourceId: createVirtualNetwork.outputs.resourceId
  skuName: bastionSkuName
}

//
// Virtual Machine Settings
//

param virtualMachineName string = 'vm-windows-02'

param adminUsername string = 'ladm_intercept'

@secure()
param adminPassword string = 'a8oa7xsBEsi8Pl4TWNUkuHQ3Xg'

var virtualMachineSettings = {
  timeZone: 'GMT Standard Time' // Get-TimeZone -ListAvailable | Select Id | Sort Id [GMT Standard Time, W. Europe Standard Time]
  osType: 'Windows'
  vmSize: 'Standard_D4als_v6'
  availabilityZone: 1
  bootDiagnostics: true
  secureBootEnabled: true
  encryptionAtHost: true
  securityType: 'TrustedLaunch'
  vTpmEnabled: true
  patchAssessmentMode: 'AutomaticByPlatform'
  patchMode: 'AutomaticByPlatform'
  imageReference: {
    publisher: 'MicrosoftWindowsServer'
    offer: 'WindowsServer'
    sku: '2025-datacenter-azure-edition'
    version: 'latest'
  }
  osDisk: {
    name: '${virtualMachineName}_OsDisk'
    caching: 'ReadWrite'
    diskSizeGB: 128
    createOption: 'FromImage'
    deleteOption: 'Delete'
    managedDisk: {
      storageAccountType: 'Premium_LRS'
    }
  }
  nicConfigurations: [
    {
      name: '${virtualMachineName}_nic-01'
      deleteOption: 'Delete'
      enableAcceleratedNetworking: true
      ipConfigurations: [
        {
          subnetResourceId: createVirtualNetwork.outputs.subnetResourceIds[1]
        }
      ]
    }
  ]
}

var virtualMachineAntiMalwareConfig = {
  enabled: true
  enableAutomaticUpgrade: true
}

//
// Azure Verified Modules - Resource Deployment Modules
//

module createResourceGroup 'br/public:avm/res/resources/resource-group:0.4.4' = {
  name: 'create-resource-group-${locationShortCode}'
  params: {
    name: resourceGroupName
    location: location
  }
}

module createNatGateway 'br/public:avm/res/network/nat-gateway:2.1.1' = if (enableNatGatewayDeployment) {
  name: 'create-nat-gateway-${locationShortCode}'
  scope: resourceGroup(resourceGroupName)
  params: {
    name: natGatewayName
    location: location
    availabilityZone: natGatewaySettings.availabilityZone
    natGatewaySku: natGatewaySettings.natGatewaySku
    publicIPAddresses: natGatewaySettings.publicIPAddresses
  }
  dependsOn: [
    createResourceGroup
  ]
}

module createRouteTable 'br/public:avm/res/network/route-table:0.4.0' = {
  name: 'create-route-table-${locationShortCode}'
  scope: resourceGroup(resourceGroupName)
  params: {
    name: routeTableName
    location: location
  }
  dependsOn: [
    createResourceGroup
  ]
}

module createNetworkSecurityGroup 'br/public:avm/res/network/network-security-group:0.5.4' = {
  name: 'create-network-security-group-${locationShortCode}'
  scope: resourceGroup(resourceGroupName)
  params: {
    name: networkSecurityGroupName
    location: location
  }
  dependsOn: [
    createResourceGroup
  ]
}

module createVirtualNetwork 'br/public:avm/res/network/virtual-network:0.10.2' = {
  name: 'create-virtual-network-${locationShortCode}'
  scope: resourceGroup(resourceGroupName)
  params: {
    name: virtualNetworkName
    location: location
    addressPrefixes: virtualNetworkSettings.addressPrefixes
    subnets: virtualNetworkSettings.subnets
    dnsServers: virtualNetworkSettings.dnsServers
  }
  dependsOn: [
    createNetworkSecurityGroup
  ]
}

module createAzureBastionHost 'br/public:avm/res/network/bastion-host:0.8.2' = {
  name: 'create-bastion-host-${locationShortCode}'
  scope: resourceGroup(resourceGroupName)
  params: {
    name: bastionHostName
    location: location
    skuName: bastionHostSettings.skuName
    virtualNetworkResourceId: bastionHostSettings.virtualNetworkResourceId
  }
  dependsOn: [
    createVirtualNetwork
  ]
}

module createVirtualMachine 'br/public:avm/res/compute/virtual-machine:0.23.0' = {
  name: 'create-virtual-machine-${locationShortCode}'
  scope: resourceGroup(resourceGroupName)
  params: {
    name: virtualMachineName
    computerName: virtualMachineName
    location: location
    adminUsername: adminUsername
    adminPassword: adminPassword
    osType: virtualMachineSettings.osType
    vmSize: virtualMachineSettings.vmSize
    availabilityZone: virtualMachineSettings.availabilityZone
    bootDiagnostics: virtualMachineSettings.bootDiagnostics
    secureBootEnabled: virtualMachineSettings.secureBootEnabled
    encryptionAtHost: virtualMachineSettings.encryptionAtHost
    securityType: virtualMachineSettings.securityType
    vTpmEnabled: virtualMachineSettings.vTpmEnabled
    timeZone: virtualMachineSettings.timeZone
    imageReference: virtualMachineSettings.imageReference
    osDisk: virtualMachineSettings.osDisk
    nicConfigurations: virtualMachineSettings.nicConfigurations
    patchAssessmentMode: virtualMachineSettings.patchAssessmentMode
    patchMode: virtualMachineSettings.patchMode
    extensionAntiMalwareConfig: virtualMachineAntiMalwareConfig
  }
  dependsOn: [
    createVirtualNetwork
  ]
}
