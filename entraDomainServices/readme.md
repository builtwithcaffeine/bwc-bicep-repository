# Microsoft Entra Domain Services

This subscription-scope Bicep deployment creates a Microsoft Entra Domain Services managed domain and its supporting network and monitoring resources. It does **not** finish the post-deployment DNS or password-hash synchronization setup needed for users and workloads to use the domain.

The deployment uses [main.bicep](./main.bicep), parameters from [main.bicepparam](./main.bicepparam), and the shared [Invoke-AzDeployment.ps1](./Invoke-AzDeployment.ps1) wrapper.

## Before you deploy

- **Plan the domain and network first.** Microsoft Entra Domain Services is limited to one managed domain per Entra tenant, and the managed domain can't be moved to another virtual network after it is enabled. Choose the domain name, Azure region, and address ranges accordingly.
- **Use a dedicated subnet.** The managed domain must use its own subnet. The default parameters create a `10.1.0.0/24` VNet and a `10.1.0.0/27` domain-services subnet. Confirm these ranges don't overlap with on-premises, peered, or other connected networks. Don't place workload VMs in the domain-services subnet.
- **Check regional availability.** The VNet and managed domain are deployed to the same selected region, which must support Domain Services.
- **Review the security and compatibility settings below.** In particular, NTLM password-hash synchronization and LDAPS are disabled by this template.
- **Permissions and tools.** The deployment identity needs subscription permissions to create the resource group and Azure resources. The wrapper also checks for, and creates if missing, the *Domain Controller Services* service principal and *AAD DC Administrators* group; it therefore needs the necessary Entra permissions for those operations. Azure CLI and Bicep must be installed.

### Parameters to review

The wrapper supplies `customerName`, `environmentType`, `location`, `locationShortCode`, and `deployedBy`. The remaining values come from `main.bicepparam`:

| Parameter | Current default | Notes |
| --- | --- | --- |
| `domainName` | `ad.builtwithcaffeine.cloud` | Managed domain DNS name. Replace if this is not the intended domain for the target tenant. |
| `resourceName` | `builtwithcaffeine` | Azure resource name for the managed domain. |
| `domainServicesSku` | `Standard` | Supported values in the template are `Standard` and `Premium`. |
| `vnetAddressSpace` | `10.1.0.0/24` | VNet address space; check for overlap. |
| `subnetAddressPrefix` | `10.1.0.0/27` | Dedicated managed-domain subnet; check it is within the VNet range. |
| `additionalRecipients` | `alerts@builtwithcaffeine.cloud` | Additional notification recipients. Set the intended operational contacts. |

The wrapper overrides its five deployment-specific parameters, so their empty defaults in `main.bicepparam` are expected when deploying through the wrapper. If deploying Bicep directly, supply valid values for them.

## Deploy

Run from this directory, substituting the intended subscription, customer, environment, and region:

```powershell
.\Invoke-AzDeployment.ps1 `
  -targetScope sub `
  -subscriptionId '<subscription-guid>' `
  -customerName 'Contoso' `
  -environmentType prod `
  -location eastus `
  -deploy
```

The wrapper authenticates with Azure, sets the selected subscription, checks/creates the required Entra service principal and administrators group, and starts an Azure subscription deployment with a what-if confirmation. The Bicep template then creates the resources listed below. Domain Services provisioning and its initial directory synchronization continue after the ARM deployment completes; allow time for the managed domain to become healthy and for its initial sync to finish.

## What the deployment creates

Names are derived from `customerName`, `environmentType`, and `locationShortCode`.

| Resource | Purpose and configuration |
| --- | --- |
| Resource group, `rg-...-domainservices-...` | Contains the resources deployed by this template. |
| Log Analytics workspace, `log-...-domainservices-...` | `PerGB2018` SKU with 90 days of retention. |
| Network security group, `nsg-...-domainservices-...` | Attached to the managed-domain subnet. Allows TCP 5986 from `AzureActiveDirectoryDomainServices` for service management, and TCP 3389 from `CorpNetSaw` for optional Microsoft support troubleshooting. Azure's default NSG rules also apply. |
| Virtual network, `vnet-...-domainservices-...` | Uses the configured address space and contains the dedicated `snet-domainservices` subnet. The subnet has `defaultOutboundAccess` disabled. |
| Microsoft Entra Domain Services managed domain | Uses the configured domain name and SKU, with one replica set in the selected region and the dedicated subnet. |
| Diagnostic settings | Sends all available logs and metrics from the managed domain to the Log Analytics workspace. |

The managed domain is configured with external access and LDAPS disabled, NTLMv1 and TLSv1 disabled, NTLM password-hash synchronization disabled, Kerberos RC4 encryption disabled, and Kerberos armoring enabled. These are security-oriented settings; verify application and service-account compatibility before deployment.

The wrapper creates the *Domain Controller Services* service principal and *AAD DC Administrators* group if they don't already exist. It does **not** automatically add the deploying user or other administrators to that group.

## Required post-deployment steps

### 1. Wait for provisioning and initial synchronization

In the Microsoft Entra admin center, open **Microsoft Entra Domain Services** and check the managed domain's provisioning state and health alerts. The initial synchronization of directory objects can take hours and, for larger directories, longer. Directory synchronization is one-way from Microsoft Entra ID to Domain Services; changes made in the managed domain do not sync back to Microsoft Entra ID.

### 2. Configure DNS

This template does not configure VNet DNS servers. After the managed domain is provisioned:

1. Find the managed domain's two DNS server (domain controller) IP addresses in its overview/properties.
2. Set the VNet's DNS servers to those addresses.
3. Configure connected or peered workload VNets to use those DNS addresses, or configure appropriate conditional forwarders.
4. Restart VMs or renew their network configuration as appropriate so they pick up the new DNS settings.

Without this step, workloads might not resolve the managed domain or locate its services. See Microsoft's [DNS configuration instructions](https://learn.microsoft.com/entra/identity/domain-services/tutorial-create-instance-advanced#update-dns-settings-for-the-azure-virtual-network).

### 3. Prepare user and service-account credentials

Domain Services uses compatible password hashes for Kerberos and NTLM-based authentication. The setup depends on where each account is authoritative:

- **Cloud-only accounts:** Each account that needs to authenticate to the managed domain must change/reset its password **after** Domain Services is enabled. This generates the required password hashes; the account isn't synchronized to Domain Services until that password change occurs. This includes cloud-only admin or service accounts that need managed-domain authentication. Coordinate service-account changes with the services that use them, and update those services if their credentials change.
- **Accounts synchronized from on-premises AD DS:** Configure Microsoft Entra Connect to synchronize the legacy password hashes required by Domain Services, then run the documented full password-hash synchronization. Continue to manage these passwords in the authoritative on-premises directory; don't reset them directly in Microsoft Entra ID as a substitute for configuring synchronization.
- **Administrators:** Add the intended admin accounts to the *AAD DC Administrators* group. The wrapper may create this group, but doesn't add members. Cloud-only admin accounts also need the post-enable password change described above if they will sign in to the managed domain.
- **Service principals/app registrations:** These are not user accounts and don't need a user password reset for Domain Services. The *Domain Controller Services* enterprise application created by the wrapper is a service principal.

Allow time for password hashes to synchronize before testing sign-in. Microsoft recommends using the user's UPN to sign in to the managed domain. See the instructions for [cloud-only accounts](https://learn.microsoft.com/entra/identity/domain-services/tutorial-create-instance#enable-user-accounts-for-azure-ad-ds) and [hybrid accounts](https://learn.microsoft.com/entra/identity/domain-services/tutorial-configure-password-hash-sync).

> **NTLM/LDAP compatibility:** This template sets `syncNtlmPasswords` to `Disabled`. Microsoft notes that users and service accounts can't perform LDAP simple binds with NTLM password-hash synchronization disabled. If an application requires NTLM password hashes or LDAP simple binds, review the design and change the security setting before deploying. See [Domain Services security guidance](https://learn.microsoft.com/entra/identity/domain-services/secure-your-domain).

### 4. Validate networking and monitoring

- Confirm the managed domain's health has no network configuration alerts. Don't add NSG or route-table rules that block required traffic; Domain Services requires outbound connectivity for management, monitoring, and synchronization.
- `AllowRD` (TCP 3389 from `CorpNetSaw`) is optional and should be disabled when Microsoft support troubleshooting access isn't required.
- Confirm diagnostic logs and metrics are arriving in the Log Analytics workspace and that the 90-day retention meets operational and compliance requirements.
- External access and LDAPS are disabled. If LDAPS is required, configure it separately with a suitable certificate and restrict inbound access to approved sources.

Microsoft's documentation includes both a PowerShell example that creates an NSG with the same inbound rules as this template and general network guidance cautioning against custom NSGs. This template follows the explicit PowerShell example; validate the resulting NSG association and managed-domain health after deployment. See [network requirements](https://learn.microsoft.com/entra/identity/domain-services/network-considerations#network-security-groups-and-required-ports) and the [PowerShell NSG example](https://learn.microsoft.com/entra/identity/domain-services/powershell-create-instance#create-a-network-security-group).
