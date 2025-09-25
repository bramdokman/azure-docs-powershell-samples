BeforeAll {
    $ErrorActionPreference = 'Stop'

    # Mock Azure Storage cmdlets
    function Mock-StorageCommands {
        Mock New-AzStorageAccount {
            return @{
                StorageAccountName = $Name
                ResourceGroupName = $ResourceGroupName
                Location = $Location
                SkuName = $SkuName
                Kind = $Kind
                ProvisioningState = 'Succeeded'
                PrimaryEndpoints = @{
                    Blob = "https://$Name.blob.core.windows.net/"
                    Queue = "https://$Name.queue.core.windows.net/"
                    Table = "https://$Name.table.core.windows.net/"
                    File = "https://$Name.file.core.windows.net/"
                }
            }
        }

        Mock Get-AzStorageAccount {
            return @{
                StorageAccountName = $Name
                Context = New-Object PSObject
            }
        }

        Mock Set-AzStorageAccount {
            return @{
                StorageAccountName = $StorageAccountName
                AccessTier = $AccessTier
            }
        }

        Mock Remove-AzStorageAccount {
            return $true
        }

        Mock New-AzStorageContainer {
            return @{
                Name = $Name
                PublicAccess = $Permission
                LastModified = Get-Date
            }
        }

        Mock Get-AzStorageContainer {
            return @{
                Name = $Name
                PublicAccess = 'Off'
            }
        }

        Mock Set-AzStorageContainerAcl {
            return @{
                Name = $Name
                PublicAccess = $Permission
            }
        }

        Mock New-AzStorageContext {
            return New-Object PSObject
        }

        Mock Set-AzStorageBlobContent {
            return @{
                Name = $Blob
                Length = 1024
                ContentType = 'application/octet-stream'
                LastModified = Get-Date
            }
        }

        Mock Get-AzStorageBlob {
            return @{
                Name = $Blob
                Length = 1024
                LastModified = Get-Date
            }
        }

        Mock New-AzStorageShare {
            return @{
                Name = $Name
                QuotaGiB = $QuotaGiB
            }
        }

        Mock New-AzStorageQueue {
            return @{
                Name = $Name
                ApproximateMessageCount = 0
            }
        }

        Mock New-AzStorageTable {
            return @{
                Name = $Name
                Uri = "https://storage.table.core.windows.net/$Name"
            }
        }
    }
}

Describe 'Storage Account Tests' -Tag 'Unit' {
    BeforeAll {
        Mock-StorageCommands
    }

    Context 'Storage Account Creation' {
        It 'Should create storage account with valid parameters' {
            # Arrange
            $storageAccountName = 'teststorage123'
            $resourceGroupName = 'test-rg'
            $location = 'East US'
            $skuName = 'Standard_LRS'
            $kind = 'StorageV2'

            # Act
            $result = New-AzStorageAccount -ResourceGroupName $resourceGroupName `
                                          -Name $storageAccountName `
                                          -Location $location `
                                          -SkuName $skuName `
                                          -Kind $kind

            # Assert
            $result | Should -Not -BeNullOrEmpty
            $result.StorageAccountName | Should -Be $storageAccountName
            $result.SkuName | Should -Be $skuName
            $result.Kind | Should -Be $kind
            $result.ProvisioningState | Should -Be 'Succeeded'
        }

        It 'Should validate storage account name requirements' {
            # Arrange
            Mock New-AzStorageAccount {
                # Storage account names must be 3-24 characters, lowercase letters and numbers only
                if ($Name -notmatch '^[a-z0-9]{3,24}$') {
                    throw "Storage account name '$Name' is invalid"
                }
                return @{ StorageAccountName = $Name }
            }

            # Act & Assert - Invalid names
            { New-AzStorageAccount -Name 'ab' -ResourceGroupName 'rg' -Location 'East US' -SkuName 'Standard_LRS' } | Should -Throw
            { New-AzStorageAccount -Name 'Test-Storage' -ResourceGroupName 'rg' -Location 'East US' -SkuName 'Standard_LRS' } | Should -Throw
            { New-AzStorageAccount -Name 'TEST123' -ResourceGroupName 'rg' -Location 'East US' -SkuName 'Standard_LRS' } | Should -Throw
            { New-AzStorageAccount -Name 'storage_123' -ResourceGroupName 'rg' -Location 'East US' -SkuName 'Standard_LRS' } | Should -Throw

            # Valid name
            $result = New-AzStorageAccount -Name 'validname123' -ResourceGroupName 'rg' -Location 'East US' -SkuName 'Standard_LRS'
            $result.StorageAccountName | Should -Be 'validname123'
        }

        It 'Should support all valid storage SKUs' {
            # Arrange
            $validSkus = @(
                'Standard_LRS',
                'Standard_ZRS',
                'Standard_GRS',
                'Standard_RAGRS',
                'Standard_GZRS',
                'Standard_RAGZRS',
                'Premium_LRS',
                'Premium_ZRS'
            )

            Mock New-AzStorageAccount {
                $supportedSkus = @(
                    'Standard_LRS', 'Standard_ZRS', 'Standard_GRS',
                    'Standard_RAGRS', 'Standard_GZRS', 'Standard_RAGZRS',
                    'Premium_LRS', 'Premium_ZRS'
                )
                if ($SkuName -notin $supportedSkus) {
                    throw "Invalid SKU: $SkuName"
                }
                return @{ SkuName = $SkuName }
            }

            # Act & Assert
            foreach ($sku in $validSkus) {
                $result = New-AzStorageAccount -Name 'test123' `
                                              -ResourceGroupName 'rg' `
                                              -Location 'East US' `
                                              -SkuName $sku
                $result.SkuName | Should -Be $sku
            }
        }

        It 'Should support different storage account kinds' {
            # Arrange
            $validKinds = @('Storage', 'StorageV2', 'BlobStorage', 'FileStorage', 'BlockBlobStorage')

            Mock New-AzStorageAccount {
                $supportedKinds = @('Storage', 'StorageV2', 'BlobStorage', 'FileStorage', 'BlockBlobStorage')
                if ($Kind -notin $supportedKinds) {
                    throw "Invalid Kind: $Kind"
                }
                return @{ Kind = $Kind }
            }

            # Act & Assert
            foreach ($kind in $validKinds) {
                $result = New-AzStorageAccount -Name 'test123' `
                                              -ResourceGroupName 'rg' `
                                              -Location 'East US' `
                                              -SkuName 'Standard_LRS' `
                                              -Kind $kind
                $result.Kind | Should -Be $kind
            }
        }
    }

    Context 'Storage Container Operations' {
        It 'Should create blob container' {
            # Arrange
            $containerName = 'testcontainer'
            $context = New-AzStorageContext

            # Act
            $result = New-AzStorageContainer -Name $containerName `
                                            -Context $context `
                                            -Permission 'Off'

            # Assert
            $result | Should -Not -BeNullOrEmpty
            $result.Name | Should -Be $containerName
            $result.PublicAccess | Should -Be 'Off'
        }

        It 'Should validate container name requirements' {
            # Arrange
            Mock New-AzStorageContainer {
                # Container names must be 3-63 chars, lowercase letters, numbers, and hyphens
                if ($Name -notmatch '^[a-z0-9]([a-z0-9-]*[a-z0-9])?$' -or $Name.Length -lt 3 -or $Name.Length -gt 63) {
                    throw "Invalid container name: $Name"
                }
                return @{ Name = $Name }
            }

            # Act & Assert - Invalid names
            { New-AzStorageContainer -Name 'a' -Context (New-AzStorageContext) } | Should -Throw
            { New-AzStorageContainer -Name 'Test-Container' -Context (New-AzStorageContext) } | Should -Throw
            { New-AzStorageContainer -Name 'test_container' -Context (New-AzStorageContext) } | Should -Throw
            { New-AzStorageContainer -Name '-testcontainer' -Context (New-AzStorageContext) } | Should -Throw
            { New-AzStorageContainer -Name 'testcontainer-' -Context (New-AzStorageContext) } | Should -Throw

            # Valid names
            $result = New-AzStorageContainer -Name 'valid-container-123' -Context (New-AzStorageContext)
            $result.Name | Should -Be 'valid-container-123'
        }

        It 'Should set container access levels' {
            # Arrange
            $accessLevels = @('Off', 'Container', 'Blob')
            $containerName = 'testcontainer'

            Mock Set-AzStorageContainerAcl {
                $validLevels = @('Off', 'Container', 'Blob')
                if ($Permission -notin $validLevels) {
                    throw "Invalid access level: $Permission"
                }
                return @{ PublicAccess = $Permission }
            }

            # Act & Assert
            foreach ($level in $accessLevels) {
                $result = Set-AzStorageContainerAcl -Name $containerName `
                                                   -Permission $level `
                                                   -Context (New-AzStorageContext)
                $result.PublicAccess | Should -Be $level
            }
        }
    }

    Context 'Blob Operations' {
        It 'Should upload blob to container' {
            # Arrange
            $containerName = 'testcontainer'
            $blobName = 'testfile.txt'
            $filePath = 'C:\temp\testfile.txt'
            $context = New-AzStorageContext

            # Act
            $result = Set-AzStorageBlobContent -File $filePath `
                                              -Container $containerName `
                                              -Blob $blobName `
                                              -Context $context

            # Assert
            $result | Should -Not -BeNullOrEmpty
            $result.Name | Should -Be $blobName
            $result.Length | Should -BeGreaterThan 0
        }

        It 'Should validate blob name requirements' {
            # Arrange
            Mock Set-AzStorageBlobContent {
                # Blob names can be up to 1024 characters
                if ($Blob.Length -gt 1024 -or $Blob.Length -eq 0) {
                    throw "Invalid blob name length"
                }
                # Check for invalid characters
                if ($Blob -match '[\x00-\x1F\x7F]') {
                    throw "Blob name contains invalid characters"
                }
                return @{ Name = $Blob }
            }

            # Act & Assert
            { Set-AzStorageBlobContent -Container 'test' -Blob '' -File 'test.txt' -Context (New-AzStorageContext) } | Should -Throw

            $longName = 'a' * 1025
            { Set-AzStorageBlobContent -Container 'test' -Blob $longName -File 'test.txt' -Context (New-AzStorageContext) } | Should -Throw

            # Valid name
            $result = Set-AzStorageBlobContent -Container 'test' -Blob 'valid/path/file.txt' -File 'test.txt' -Context (New-AzStorageContext)
            $result.Name | Should -Be 'valid/path/file.txt'
        }

        It 'Should handle blob tiers' {
            # Arrange
            $tiers = @('Hot', 'Cool', 'Archive')

            Mock Set-AzStorageBlobContent {
                $validTiers = @('Hot', 'Cool', 'Archive')
                if ($StandardBlobTier -and $StandardBlobTier -notin $validTiers) {
                    throw "Invalid blob tier: $StandardBlobTier"
                }
                return @{ AccessTier = $StandardBlobTier }
            }

            # Act & Assert
            foreach ($tier in $tiers) {
                $result = Set-AzStorageBlobContent -Container 'test' `
                                                  -Blob 'file.txt' `
                                                  -File 'test.txt' `
                                                  -StandardBlobTier $tier `
                                                  -Context (New-AzStorageContext)
                $result.AccessTier | Should -Be $tier
            }
        }
    }

    Context 'File Share Operations' {
        It 'Should create file share with quota' {
            # Arrange
            $shareName = 'testshare'
            $quotaGiB = 100
            $context = New-AzStorageContext

            # Act
            $result = New-AzStorageShare -Name $shareName `
                                        -QuotaGiB $quotaGiB `
                                        -Context $context

            # Assert
            $result | Should -Not -BeNullOrEmpty
            $result.Name | Should -Be $shareName
            $result.QuotaGiB | Should -Be $quotaGiB
        }

        It 'Should validate file share quota limits' {
            # Arrange
            Mock New-AzStorageShare {
                # File share quota: 1 GiB to 102400 GiB (100 TiB)
                if ($QuotaGiB -lt 1 -or $QuotaGiB -gt 102400) {
                    throw "Quota must be between 1 and 102400 GiB"
                }
                return @{ QuotaGiB = $QuotaGiB }
            }

            # Act & Assert
            { New-AzStorageShare -Name 'share' -QuotaGiB 0 -Context (New-AzStorageContext) } | Should -Throw
            { New-AzStorageShare -Name 'share' -QuotaGiB 102401 -Context (New-AzStorageContext) } | Should -Throw

            # Valid quotas
            $result1 = New-AzStorageShare -Name 'share' -QuotaGiB 1 -Context (New-AzStorageContext)
            $result1.QuotaGiB | Should -Be 1

            $result2 = New-AzStorageShare -Name 'share' -QuotaGiB 102400 -Context (New-AzStorageContext)
            $result2.QuotaGiB | Should -Be 102400
        }
    }

    Context 'Queue and Table Operations' {
        It 'Should create storage queue' {
            # Arrange
            $queueName = 'testqueue'
            $context = New-AzStorageContext

            # Act
            $result = New-AzStorageQueue -Name $queueName -Context $context

            # Assert
            $result | Should -Not -BeNullOrEmpty
            $result.Name | Should -Be $queueName
            $result.ApproximateMessageCount | Should -Be 0
        }

        It 'Should create storage table' {
            # Arrange
            $tableName = 'testtable'
            $context = New-AzStorageContext

            # Act
            $result = New-AzStorageTable -Name $tableName -Context $context

            # Assert
            $result | Should -Not -BeNullOrEmpty
            $result.Name | Should -Be $tableName
            $result.Uri | Should -Match $tableName
        }

        It 'Should validate queue and table names' {
            # Arrange
            Mock New-AzStorageQueue {
                # Queue names: 3-63 chars, lowercase letters, numbers, and hyphens
                if ($Name -notmatch '^[a-z0-9]([a-z0-9-]*[a-z0-9])?$' -or $Name.Length -lt 3 -or $Name.Length -gt 63) {
                    throw "Invalid queue name: $Name"
                }
                return @{ Name = $Name }
            }

            Mock New-AzStorageTable {
                # Table names: 3-63 chars, alphanumeric only, must start with letter
                if ($Name -notmatch '^[A-Za-z][A-Za-z0-9]{2,62}$') {
                    throw "Invalid table name: $Name"
                }
                return @{ Name = $Name }
            }

            # Act & Assert - Queues
            { New-AzStorageQueue -Name 'Q' -Context (New-AzStorageContext) } | Should -Throw
            { New-AzStorageQueue -Name 'queue_name' -Context (New-AzStorageContext) } | Should -Throw

            # Act & Assert - Tables
            { New-AzStorageTable -Name '123table' -Context (New-AzStorageContext) } | Should -Throw
            { New-AzStorageTable -Name 'table-name' -Context (New-AzStorageContext) } | Should -Throw

            # Valid names
            $queue = New-AzStorageQueue -Name 'valid-queue-123' -Context (New-AzStorageContext)
            $queue.Name | Should -Be 'valid-queue-123'

            $table = New-AzStorageTable -Name 'ValidTable123' -Context (New-AzStorageContext)
            $table.Name | Should -Be 'ValidTable123'
        }
    }

    Context 'Storage Account Management' {
        It 'Should update storage account access tier' {
            # Arrange
            $storageAccountName = 'teststorage'
            $resourceGroupName = 'test-rg'
            $accessTier = 'Cool'

            # Act
            $result = Set-AzStorageAccount -ResourceGroupName $resourceGroupName `
                                          -StorageAccountName $storageAccountName `
                                          -AccessTier $accessTier

            # Assert
            $result | Should -Not -BeNullOrEmpty
            $result.AccessTier | Should -Be $accessTier
        }

        It 'Should validate access tier options' {
            # Arrange
            Mock Set-AzStorageAccount {
                $validTiers = @('Hot', 'Cool')
                if ($AccessTier -notin $validTiers) {
                    throw "Invalid access tier: $AccessTier"
                }
                return @{ AccessTier = $AccessTier }
            }

            # Act & Assert
            { Set-AzStorageAccount -StorageAccountName 'test' -ResourceGroupName 'rg' -AccessTier 'Archive' } | Should -Throw
            { Set-AzStorageAccount -StorageAccountName 'test' -ResourceGroupName 'rg' -AccessTier 'Warm' } | Should -Throw

            # Valid tiers
            $result = Set-AzStorageAccount -StorageAccountName 'test' -ResourceGroupName 'rg' -AccessTier 'Cool'
            $result.AccessTier | Should -Be 'Cool'
        }

        It 'Should delete storage account' {
            # Arrange
            $storageAccountName = 'teststorage'
            $resourceGroupName = 'test-rg'

            # Act
            $result = Remove-AzStorageAccount -ResourceGroupName $resourceGroupName `
                                             -Name $storageAccountName `
                                             -Force

            # Assert
            $result | Should -Be $true
        }
    }
}