BeforeAll {
    $ErrorActionPreference = 'Stop'

    # Mock Azure cmdlets
    function Mock-VmssCommands {
        Mock New-AzResourceGroup {
            return @{
                ResourceGroupName = $ResourceGroupName
                Location = $Location
                ProvisioningState = 'Succeeded'
            }
        }

        Mock New-AzVmss {
            return @{
                ResourceGroupName = $ResourceGroupName
                Name = $VMScaleSetName
                Location = $Location
                Sku = @{
                    Name = $VmSku
                    Capacity = $InstanceCount
                }
                ProvisioningState = 'Succeeded'
            }
        }

        Mock Get-AzVmss {
            return @{
                Name = $Name
                ResourceGroupName = $ResourceGroupName
                Sku = @{ Capacity = 3 }
            }
        }

        Mock Update-AzVmss {
            return @{
                Name = $Name
                Sku = @{ Capacity = $Capacity }
            }
        }

        Mock Remove-AzVmss {
            return $true
        }

        Mock New-AzVmssConfig {
            return @{
                SkuName = $SkuName
                SkuCapacity = $SkuCapacity
                UpgradePolicyMode = $UpgradePolicyMode
            }
        }

        Mock Set-AzVmssStorageProfile {
            param($VirtualMachineScaleSet)
            $VirtualMachineScaleSet | Add-Member -MemberType NoteProperty -Name StorageProfile -Value @{
                ImageReference = @{ Id = $ImageReferenceId }
                OsDiskCaching = $OsDiskCaching
            } -Force
            return $VirtualMachineScaleSet
        }

        Mock Set-AzVmssOsProfile {
            param($VirtualMachineScaleSet)
            $VirtualMachineScaleSet | Add-Member -MemberType NoteProperty -Name OsProfile -Value @{
                AdminUsername = $AdminUsername
                AdminPassword = $AdminPassword
                ComputerNamePrefix = $ComputerNamePrefix
            } -Force
            return $VirtualMachineScaleSet
        }

        Mock Add-AzVmssNetworkInterfaceConfiguration {
            param($VirtualMachineScaleSet)
            $VirtualMachineScaleSet | Add-Member -MemberType NoteProperty -Name NetworkProfile -Value @{
                NetworkInterfaceConfigurations = @(@{
                    Name = $Name
                    Primary = $Primary
                })
            } -Force
            return $VirtualMachineScaleSet
        }

        Mock New-AzVmssIpConfig {
            return @{
                Name = $Name
                SubnetId = $SubnetId
            }
        }
    }
}

Describe 'Virtual Machine Scale Set Tests' -Tag 'Unit' {
    BeforeAll {
        Mock-VmssCommands
    }

    Context 'Create Simple Scale Set' {
        It 'Should create a basic VMSS with minimum parameters' {
            # Arrange
            $resourceGroupName = 'test-rg'
            $vmssName = 'test-vmss'
            $location = 'East US'
            $vmSku = 'Standard_B2s'
            $instanceCount = 3

            # Act
            $result = New-AzVmss -ResourceGroupName $resourceGroupName `
                               -VMScaleSetName $vmssName `
                               -Location $location `
                               -VmSku $vmSku `
                               -InstanceCount $instanceCount

            # Assert
            $result | Should -Not -BeNullOrEmpty
            $result.Name | Should -Be $vmssName
            $result.Sku.Capacity | Should -Be $instanceCount
            $result.ProvisioningState | Should -Be 'Succeeded'
        }

        It 'Should validate instance count limits' {
            # Arrange
            Mock New-AzVmss {
                if ($InstanceCount -gt 1000) {
                    throw "Instance count exceeds maximum limit"
                }
                return @{ InstanceCount = $InstanceCount }
            }

            # Act & Assert
            { New-AzVmss -ResourceGroupName 'test-rg' `
                        -VMScaleSetName 'test-vmss' `
                        -Location 'East US' `
                        -VmSku 'Standard_B2s' `
                        -InstanceCount 1001 } | Should -Throw
        }

        It 'Should handle zero instance count' {
            # Arrange
            Mock New-AzVmss {
                if ($InstanceCount -eq 0) {
                    return @{
                        Name = $VMScaleSetName
                        Sku = @{ Capacity = 0 }
                        State = 'Stopped'
                    }
                }
                return @{ InstanceCount = $InstanceCount }
            }

            # Act
            $result = New-AzVmss -ResourceGroupName 'test-rg' `
                               -VMScaleSetName 'test-vmss' `
                               -Location 'East US' `
                               -VmSku 'Standard_B2s' `
                               -InstanceCount 0

            # Assert
            $result.Sku.Capacity | Should -Be 0
        }
    }

    Context 'Zone-Redundant Scale Set' {
        It 'Should create zone-redundant VMSS' {
            # Arrange
            Mock New-AzVmss {
                return @{
                    Name = $VMScaleSetName
                    Zones = $Zones
                    ProvisioningState = 'Succeeded'
                }
            }

            $zones = @('1', '2', '3')

            # Act
            $result = New-AzVmss -ResourceGroupName 'test-rg' `
                               -VMScaleSetName 'test-vmss-zr' `
                               -Location 'East US 2' `
                               -VmSku 'Standard_B2s' `
                               -Zone $zones

            # Assert
            $result.Zones | Should -Be $zones
        }

        It 'Should validate zone availability for region' {
            # Arrange
            Mock New-AzVmss {
                $zonesSupported = @{
                    'East US 2' = @('1', '2', '3')
                    'West US' = @()
                }

                if ($Location -in $zonesSupported.Keys) {
                    if ($Zone -and $zonesSupported[$Location].Count -eq 0) {
                        throw "Availability zones not supported in $Location"
                    }
                }
                return @{ Location = $Location }
            }

            # Act & Assert
            { New-AzVmss -ResourceGroupName 'test-rg' `
                        -VMScaleSetName 'test-vmss' `
                        -Location 'West US' `
                        -VmSku 'Standard_B2s' `
                        -Zone @('1') } | Should -Throw
        }
    }

    Context 'Scale Set with Custom Configuration' {
        It 'Should create VMSS with custom image' {
            # Arrange
            $vmssConfig = New-AzVmssConfig -Location 'East US' `
                                          -SkuName 'Standard_B2s' `
                                          -SkuCapacity 2 `
                                          -UpgradePolicyMode 'Automatic'

            $imageUri = '/subscriptions/sub-id/resourceGroups/rg/providers/Microsoft.Compute/images/custom-image'

            # Act
            $vmssConfig = Set-AzVmssStorageProfile -VirtualMachineScaleSet $vmssConfig `
                                                  -ImageReferenceId $imageUri `
                                                  -OsDiskCaching 'ReadWrite'

            # Assert
            $vmssConfig.StorageProfile | Should -Not -BeNullOrEmpty
            $vmssConfig.StorageProfile.ImageReference.Id | Should -Be $imageUri
        }

        It 'Should configure OS profile with credentials' {
            # Arrange
            $vmssConfig = @{}
            $adminUser = 'azureuser'
            $adminPass = 'ComplexP@ssw0rd!'
            $computerPrefix = 'vmss'

            # Act
            $vmssConfig = Set-AzVmssOsProfile -VirtualMachineScaleSet $vmssConfig `
                                             -AdminUsername $adminUser `
                                             -AdminPassword $adminPass `
                                             -ComputerNamePrefix $computerPrefix

            # Assert
            $vmssConfig.OsProfile | Should -Not -BeNullOrEmpty
            $vmssConfig.OsProfile.AdminUsername | Should -Be $adminUser
            $vmssConfig.OsProfile.ComputerNamePrefix | Should -Be $computerPrefix
        }

        It 'Should validate password complexity' {
            # Arrange
            Mock Set-AzVmssOsProfile {
                if ($AdminPassword -notmatch '^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)(?=.*[@$!%*?&])[A-Za-z\d@$!%*?&]{12,}$') {
                    throw "Password does not meet complexity requirements"
                }
                return @{ OsProfile = @{ AdminPassword = $AdminPassword } }
            }

            # Act & Assert
            { Set-AzVmssOsProfile -VirtualMachineScaleSet @{} `
                                -AdminUsername 'user' `
                                -AdminPassword 'weak' `
                                -ComputerNamePrefix 'vm' } | Should -Throw
        }
    }

    Context 'Scale Set with Data Disks' {
        It 'Should attach data disks to VMSS' {
            # Arrange
            Mock Add-AzVmssDataDisk {
                param($VirtualMachineScaleSet)
                if (-not $VirtualMachineScaleSet.DataDisks) {
                    $VirtualMachineScaleSet | Add-Member -MemberType NoteProperty -Name DataDisks -Value @() -Force
                }
                $VirtualMachineScaleSet.DataDisks += @{
                    Lun = $Lun
                    DiskSizeGB = $DiskSizeGB
                    CreateOption = $CreateOption
                    Caching = $Caching
                }
                return $VirtualMachineScaleSet
            }

            $vmssConfig = @{ DataDisks = @() }

            # Act
            $vmssConfig = Add-AzVmssDataDisk -VirtualMachineScaleSet $vmssConfig `
                                            -Lun 0 `
                                            -DiskSizeGB 128 `
                                            -CreateOption 'Empty' `
                                            -Caching 'ReadWrite'

            # Assert
            $vmssConfig.DataDisks.Count | Should -Be 1
            $vmssConfig.DataDisks[0].DiskSizeGB | Should -Be 128
        }

        It 'Should validate disk size limits' {
            # Arrange
            Mock Add-AzVmssDataDisk {
                if ($DiskSizeGB -gt 32767) {
                    throw "Disk size exceeds maximum limit"
                }
                return @{ DiskSize = $DiskSizeGB }
            }

            # Act & Assert
            { Add-AzVmssDataDisk -VirtualMachineScaleSet @{} `
                               -Lun 0 `
                               -DiskSizeGB 32768 `
                               -CreateOption 'Empty' `
                               -Caching 'None' } | Should -Throw
        }

        It 'Should validate LUN uniqueness' {
            # Arrange
            Mock Add-AzVmssDataDisk {
                param($VirtualMachineScaleSet)
                if ($VirtualMachineScaleSet.DataDisks) {
                    $existingLuns = $VirtualMachineScaleSet.DataDisks | ForEach-Object { $_.Lun }
                    if ($Lun -in $existingLuns) {
                        throw "LUN $Lun is already in use"
                    }
                }
                return $VirtualMachineScaleSet
            }

            $vmssConfig = @{
                DataDisks = @(
                    @{ Lun = 0; DiskSizeGB = 128 }
                )
            }

            # Act & Assert
            { Add-AzVmssDataDisk -VirtualMachineScaleSet $vmssConfig `
                               -Lun 0 `
                               -DiskSizeGB 256 `
                               -CreateOption 'Empty' `
                               -Caching 'None' } | Should -Throw
        }
    }

    Context 'Scale Set Operations' {
        It 'Should scale out VMSS' {
            # Arrange
            $resourceGroupName = 'test-rg'
            $vmssName = 'test-vmss'
            $newCapacity = 5

            Mock Get-AzVmss {
                return @{
                    Name = $Name
                    ResourceGroupName = $ResourceGroupName
                    Sku = @{ Capacity = 3 }
                }
            }

            Mock Update-AzVmss {
                $vmss = $VirtualMachineScaleSet
                $vmss.Sku.Capacity = $newCapacity
                return $vmss
            }

            # Act
            $vmss = Get-AzVmss -ResourceGroupName $resourceGroupName -Name $vmssName
            $vmss.Sku.Capacity = $newCapacity
            $result = Update-AzVmss -VirtualMachineScaleSet $vmss

            # Assert
            $result.Sku.Capacity | Should -Be $newCapacity
        }

        It 'Should handle scale-in operations' {
            # Arrange
            Mock Update-AzVmss {
                $vmss = $VirtualMachineScaleSet
                if ($vmss.Sku.Capacity -lt 1) {
                    throw "Cannot scale below 1 instance"
                }
                return $vmss
            }

            $vmss = @{
                Sku = @{ Capacity = 0 }
            }

            # Act & Assert
            { Update-AzVmss -VirtualMachineScaleSet $vmss } | Should -Throw
        }

        It 'Should delete VMSS and clean up resources' {
            # Arrange
            $resourceGroupName = 'test-rg'
            $vmssName = 'test-vmss'

            # Act
            $result = Remove-AzVmss -ResourceGroupName $resourceGroupName `
                                  -Name $vmssName `
                                  -Force

            # Assert
            $result | Should -Be $true
        }
    }
}