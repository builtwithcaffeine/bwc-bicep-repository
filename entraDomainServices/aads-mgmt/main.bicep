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
  enableFileCopy: bool
  enableKerberos: bool
  skuName: bastionSkuType
  virtualNetworkResourceId: string
}

//
// Parameters
//

@description('Customer Name')
param customerName string

@description('Azure Location')
param location string

@description('Azure Location - Short Code Suffix')
param locationShortCode string

@description('Environment Type')
param environment environmentType

@description('Enable or disable NAT Gateway deployment')
param enableNatGatewayDeployment bool

//
// Resource Names
//

var resourceGroupName = 'rg-${customerName}-aads-mgmt-${environment}-${locationShortCode}'

var natGatewayName = 'ng-${customerName}-aads-mgmt-${environment}-${locationShortCode}'

var routeTableName = 'rt-${customerName}-aads-mgmt-${environment}-${locationShortCode}'

var networkSecurityGroupName = 'nsg-${customerName}-aads-mgmt${environment}-${locationShortCode}'

var virtualNetworkName = 'vnet-${customerName}-aads-mgmt-${environment}-${locationShortCode}'

var bastionHostName = 'bas-${customerName}-aads-mgmt-bastion-${environment}'

var bastionPublicIpName = '${bastionHostName}-pip'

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
param virtualNetworkAddressPrefixes string[]

@description('Azure Bastion Subnet Address Prefix')
param azureBastionSubnetAddressPrefix string

@description('Compute Subnet Address Prefix')
param computeSubnetAddressPrefix string

@description('Virtual Network DNS Servers')
param virtualNetworkDnsServers string[]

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
  dnsServers: virtualNetworkDnsServers
}

//
// Bastion Host Settings
//

param bastionSkuName bastionSkuType

var bastionHostSettings bastionHostType = {
  enableFileCopy: true
  enableKerberos: true
  skuName: bastionSkuName
  virtualNetworkResourceId: createVirtualNetwork.outputs.resourceId
}

//
// Virtual Machine Settings
//

param virtualMachineName string

param adminUsername string

@secure()
param adminPassword string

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

module createBationPublicIp 'br/public:avm/res/network/public-ip-address:0.13.0' = {
  name: 'create-bastion-public-ip-${locationShortCode}'
  scope: resourceGroup(resourceGroupName)
  params: {
    name: bastionPublicIpName
    location: location
  }
  dependsOn: [
    createResourceGroup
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
    enableFileCopy: bastionHostSettings.enableFileCopy
    enableKerberos: bastionHostSettings.enableKerberos
    bastionSubnetPublicIpResourceId: createBationPublicIp.outputs.resourceId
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
