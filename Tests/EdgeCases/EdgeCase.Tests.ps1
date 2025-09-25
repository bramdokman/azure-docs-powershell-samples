BeforeAll {
    $ErrorActionPreference = 'Stop'

    # Mock functions for edge case testing
    function Mock-EdgeCaseCommands {
        Mock Select-AzSubscription {}
        Mock New-AzResourceGroup {}
        Mock Get-AzResourceGroup {}
        Mock Remove-AzResourceGroup {}
        Mock New-AzStorageAccount {}
        Mock New-AzVirtualNetwork {}
        Mock New-AzVm {}
        Mock New-AzVmss {}
        Mock New-AzSqlDatabase {}
        Mock New-AzWebApp {}
    }
}

Describe 'Edge Case Tests' -Tag 'EdgeCase' {
    BeforeAll {
        Mock-EdgeCaseCommands
    }

    Context 'Resource Naming Edge Cases' {
        It 'Should handle maximum length resource names' {
            # Arrange
            $maxLengthName = 'a' * 63  # Max length for many Azure resources
            Mock New-AzResourceGroup {
                if ($Name.Length -gt 90) {
                    throw "Resource group name too long"
                }
                return @{ ResourceGroupName = $Name }
            }

            # Act & Assert
            $result = New-AzResourceGroup -Name $maxLengthName -Location 'East US'
            $result.ResourceGroupName | Should -Be $maxLengthName
        }

        It 'Should handle minimum length resource names' {
            # Arrange
            $minLengthName = 'a'  # Single character name
            Mock New-AzResourceGroup {
                if ($Name.Length -lt 1) {
                    throw "Resource group name too short"
                }
                return @{ ResourceGroupName = $Name }
            }

            # Act & Assert
            $result = New-AzResourceGroup -Name $minLengthName -Location 'East US'
            $result.ResourceGroupName | Should -Be $minLengthName
        }

        It 'Should reject names with invalid characters' {
            # Arrange
            $invalidNames = @(
                'test@group',       # @ symbol
                'test#group',       # # symbol
                'test group',       # space
                'test/group',       # forward slash
                'test\group',       # backslash
                'test:group',       # colon
                'test;group',       # semicolon
                'test,group',       # comma
                'test<group>',      # angle brackets
                'test|group',       # pipe
                'test?group',       # question mark
                'test*group'        # asterisk
            )

            Mock New-AzResourceGroup {
                if ($Name -match '[^a-zA-Z0-9._-]') {
                    throw "Invalid characters in resource name"
                }
                return @{ ResourceGroupName = $Name }
            }

            # Act & Assert
            foreach ($invalidName in $invalidNames) {
                { New-AzResourceGroup -Name $invalidName -Location 'East US' } | Should -Throw
            }
        }

        It 'Should handle Unicode characters in resource names' {
            # Arrange
            $unicodeNames = @(
                'test-资源-group',
                'test-リソース-group',
                'test-자원-group',
                'test-😀-group'
            )

            Mock New-AzResourceGroup {
                if ($Name -match '[^\x00-\x7F]') {
                    throw "Unicode characters not allowed"
                }
                return @{ ResourceGroupName = $Name }
            }

            # Act & Assert
            foreach ($unicodeName in $unicodeNames) {
                { New-AzResourceGroup -Name $unicodeName -Location 'East US' } | Should -Throw
            }
        }

        It 'Should handle reserved Azure keywords' {
            # Arrange
            $reservedNames = @(
                'microsoft',
                'azure',
                'windows',
                'admin',
                'administrator',
                'root',
                'guest'
            )

            Mock New-AzStorageAccount {
                $reserved = @('microsoft', 'azure', 'windows', 'admin', 'administrator', 'root', 'guest')
                foreach ($keyword in $reserved) {
                    if ($Name -match $keyword) {
                        throw "Name contains reserved keyword: $keyword"
                    }
                }
                return @{ StorageAccountName = $Name }
            }

            # Act & Assert
            foreach ($reservedName in $reservedNames) {
                { New-AzStorageAccount -ResourceGroupName 'test-rg' `
                                      -Name $reservedName `
                                      -Location 'East US' `
                                      -SkuName 'Standard_LRS' } | Should -Throw
            }
        }
    }

    Context 'Location and Region Edge Cases' {
        It 'Should handle all valid Azure regions' {
            # Arrange
            $validRegions = @(
                'East US', 'East US 2', 'West US', 'West US 2', 'West US 3',
                'Central US', 'North Central US', 'South Central US',
                'Canada East', 'Canada Central',
                'North Europe', 'West Europe',
                'UK South', 'UK West',
                'Japan East', 'Japan West',
                'Southeast Asia', 'East Asia',
                'Australia East', 'Australia Southeast', 'Australia Central'
            )

            Mock New-AzResourceGroup {
                $validLocations = @(
                    'East US', 'East US 2', 'West US', 'West US 2', 'West US 3',
                    'Central US', 'North Central US', 'South Central US',
                    'Canada East', 'Canada Central',
                    'North Europe', 'West Europe',
                    'UK South', 'UK West',
                    'Japan East', 'Japan West',
                    'Southeast Asia', 'East Asia',
                    'Australia East', 'Australia Southeast', 'Australia Central'
                )

                if ($Location -notin $validLocations) {
                    throw "Invalid location: $Location"
                }
                return @{ Location = $Location }
            }

            # Act & Assert
            foreach ($region in $validRegions) {
                $result = New-AzResourceGroup -Name 'test-rg' -Location $region
                $result.Location | Should -Be $region
            }
        }

        It 'Should reject invalid region names' {
            # Arrange
            $invalidRegions = @(
                'InvalidRegion',
                'US East',  # Wrong format
                'europe',   # Lowercase
                'EAST US',  # Uppercase
                ''          # Empty string
            )

            Mock New-AzResourceGroup {
                $validLocations = @('East US', 'West US', 'North Europe', 'West Europe')
                if ($Location -notin $validLocations) {
                    throw "Invalid location: $Location"
                }
                return @{ Location = $Location }
            }

            # Act & Assert
            foreach ($region in $invalidRegions) {
                { New-AzResourceGroup -Name 'test-rg' -Location $region } | Should -Throw
            }
        }
    }

    Context 'Parameter Validation Edge Cases' {
        It 'Should handle null parameters appropriately' {
            # Arrange
            Mock New-AzResourceGroup {
                if (-not $Name) {
                    throw "Name parameter cannot be null"
                }
                if (-not $Location) {
                    throw "Location parameter cannot be null"
                }
                return @{ ResourceGroupName = $Name }
            }

            # Act & Assert
            { New-AzResourceGroup -Name $null -Location 'East US' } | Should -Throw
            { New-AzResourceGroup -Name 'test-rg' -Location $null } | Should -Throw
        }

        It 'Should handle empty string parameters' {
            # Arrange
            Mock New-AzResourceGroup {
                if ([string]::IsNullOrWhiteSpace($Name)) {
                    throw "Name parameter cannot be empty"
                }
                if ([string]::IsNullOrWhiteSpace($Location)) {
                    throw "Location parameter cannot be empty"
                }
                return @{ ResourceGroupName = $Name }
            }

            # Act & Assert
            { New-AzResourceGroup -Name '' -Location 'East US' } | Should -Throw
            { New-AzResourceGroup -Name 'test-rg' -Location '' } | Should -Throw
            { New-AzResourceGroup -Name '   ' -Location 'East US' } | Should -Throw
        }

        It 'Should handle extremely large parameter values' {
            # Arrange
            $veryLongString = 'a' * 10000  # 10,000 characters
            Mock New-AzResourceGroup {
                if ($Name.Length -gt 90) {
                    throw "Name exceeds maximum length"
                }
                return @{ ResourceGroupName = $Name }
            }

            # Act & Assert
            { New-AzResourceGroup -Name $veryLongString -Location 'East US' } | Should -Throw
        }
    }

    Context 'Numeric Boundary Edge Cases' {
        It 'Should handle VM scale set instance count boundaries' {
            # Arrange
            $boundaryValues = @(
                @{ Count = 0; ShouldSucceed = $true },
                @{ Count = 1; ShouldSucceed = $true },
                @{ Count = 1000; ShouldSucceed = $true },
                @{ Count = 1001; ShouldSucceed = $false },
                @{ Count = -1; ShouldSucceed = $false },
                @{ Count = [int]::MaxValue; ShouldSucceed = $false }
            )

            Mock New-AzVmss {
                if ($InstanceCount -lt 0 -or $InstanceCount -gt 1000) {
                    throw "Instance count must be between 0 and 1000"
                }
                return @{ InstanceCount = $InstanceCount }
            }

            # Act & Assert
            foreach ($test in $boundaryValues) {
                if ($test.ShouldSucceed) {
                    $result = New-AzVmss -ResourceGroupName 'test-rg' `
                                       -VMScaleSetName 'test-vmss' `
                                       -Location 'East US' `
                                       -InstanceCount $test.Count
                    $result.InstanceCount | Should -Be $test.Count
                }
                else {
                    { New-AzVmss -ResourceGroupName 'test-rg' `
                               -VMScaleSetName 'test-vmss' `
                               -Location 'East US' `
                               -InstanceCount $test.Count } | Should -Throw
                }
            }
        }

        It 'Should handle storage account capacity limits' {
            # Arrange
            $diskSizes = @(
                @{ Size = 0; Valid = $false },
                @{ Size = 1; Valid = $true },
                @{ Size = 32; Valid = $true },
                @{ Size = 64; Valid = $true },
                @{ Size = 128; Valid = $true },
                @{ Size = 256; Valid = $true },
                @{ Size = 512; Valid = $true },
                @{ Size = 1024; Valid = $true },
                @{ Size = 2048; Valid = $true },
                @{ Size = 4096; Valid = $true },
                @{ Size = 8192; Valid = $true },
                @{ Size = 16384; Valid = $true },
                @{ Size = 32767; Valid = $true },
                @{ Size = 32768; Valid = $false }
            )

            Mock New-AzDisk {
                $validSizes = @(1, 32, 64, 128, 256, 512, 1024, 2048, 4096, 8192, 16384, 32767)
                if ($DiskSizeGB -notin $validSizes -and ($DiskSizeGB -lt 1 -or $DiskSizeGB -gt 32767)) {
                    throw "Invalid disk size: $DiskSizeGB GB"
                }
                return @{ DiskSizeGB = $DiskSizeGB }
            }

            # Act & Assert
            foreach ($test in $diskSizes) {
                if ($test.Valid) {
                    $result = New-AzDisk -ResourceGroupName 'test-rg' `
                                       -DiskName 'test-disk' `
                                       -Location 'East US' `
                                       -DiskSizeGB $test.Size
                    $result.DiskSizeGB | Should -Be $test.Size
                }
                else {
                    { New-AzDisk -ResourceGroupName 'test-rg' `
                               -DiskName 'test-disk' `
                               -Location 'East US' `
                               -DiskSizeGB $test.Size } | Should -Throw
                }
            }
        }
    }

    Context 'Concurrent Operations Edge Cases' {
        It 'Should handle rapid sequential resource creation' {
            # Arrange
            $resources = @()
            Mock New-AzResourceGroup {
                Start-Sleep -Milliseconds 10  # Simulate API latency
                return @{
                    ResourceGroupName = $Name
                    CreatedTime = Get-Date
                }
            }

            # Act
            for ($i = 1; $i -le 10; $i++) {
                $resources += New-AzResourceGroup -Name "test-rg-$i" -Location 'East US'
            }

            # Assert
            $resources.Count | Should -Be 10
            $resources | ForEach-Object { $_.ResourceGroupName | Should -Match 'test-rg-\d+' }
        }

        It 'Should handle resource name conflicts' {
            # Arrange
            $existingResources = @('test-rg-1', 'test-rg-2', 'test-rg-3')
            Mock New-AzResourceGroup {
                if ($Name -in $script:existingResources) {
                    throw "Resource group '$Name' already exists"
                }
                $script:existingResources += $Name
                return @{ ResourceGroupName = $Name }
            }

            # Act & Assert
            { New-AzResourceGroup -Name 'test-rg-1' -Location 'East US' } | Should -Throw
            { New-AzResourceGroup -Name 'test-rg-4' -Location 'East US' } | Should -Not -Throw
        }
    }

    Context 'Error Recovery Edge Cases' {
        It 'Should handle transient network failures' {
            # Arrange
            $attemptCount = 0
            Mock New-AzResourceGroup {
                $script:attemptCount++
                if ($script:attemptCount -le 2) {
                    throw "Network timeout"
                }
                return @{ ResourceGroupName = $Name }
            }

            # Act - Retry logic
            $maxRetries = 3
            $result = $null
            for ($i = 1; $i -le $maxRetries; $i++) {
                try {
                    $result = New-AzResourceGroup -Name 'test-rg' -Location 'East US'
                    break
                }
                catch {
                    if ($i -eq $maxRetries) {
                        throw
                    }
                    Start-Sleep -Seconds 1
                }
            }

            # Assert
            $result | Should -Not -BeNullOrEmpty
            $script:attemptCount | Should -Be 3
        }

        It 'Should handle partial resource creation failures' {
            # Arrange
            $createdResources = @()
            Mock New-AzVm {
                if ($Name -eq 'vm-3') {
                    throw "Insufficient quota"
                }
                $script:createdResources += $Name
                return @{ Name = $Name }
            }

            # Act
            $vms = @('vm-1', 'vm-2', 'vm-3', 'vm-4')
            $errors = @()

            foreach ($vm in $vms) {
                try {
                    New-AzVm -ResourceGroupName 'test-rg' -Name $vm -Location 'East US'
                }
                catch {
                    $errors += $_
                }
            }

            # Assert
            $script:createdResources.Count | Should -Be 3
            $errors.Count | Should -Be 1
            $script:createdResources | Should -Contain 'vm-1'
            $script:createdResources | Should -Contain 'vm-2'
            $script:createdResources | Should -Contain 'vm-4'
            $script:createdResources | Should -Not -Contain 'vm-3'
        }
    }
}