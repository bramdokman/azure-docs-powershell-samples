# Edge Case and Boundary Condition Tests for Azure PowerShell Samples
BeforeAll {
    # Import test helper module
    Import-Module "$PSScriptRoot/../Test-Helper.ps1" -Force

    # Import Pester module
    Import-Module Pester -Force
}

Describe "Resource Naming Edge Cases" -Tags 'EdgeCase', 'Naming' {

    Context "Resource name boundary conditions" {

        It "Should handle maximum length resource names" {
            # Azure Resource Group: 1-90 characters
            $maxRgName = "a" * 90
            $maxRgName.Length | Should -Be 90

            Mock New-AzResourceGroup {
                param($Name)
                if ($Name.Length -gt 90) {
                    throw "Resource group name too long"
                }
                return @{ ResourceGroupName = $Name }
            }

            $result = New-AzResourceGroup -Name $maxRgName
            $result.ResourceGroupName | Should -Be $maxRgName

            # Test over limit
            $tooLongRgName = "a" * 91
            { New-AzResourceGroup -Name $tooLongRgName } | Should -Throw
        }

        It "Should handle minimum length resource names" {
            # Most Azure resources require at least 1 character
            $minName = "a"
            $minName.Length | Should -Be 1

            Mock New-AzResourceGroup {
                param($Name)
                if ($Name.Length -lt 1) {
                    throw "Resource group name too short"
                }
                return @{ ResourceGroupName = $Name }
            }

            $result = New-AzResourceGroup -Name $minName
            $result.ResourceGroupName | Should -Be $minName

            # Test empty name
            { New-AzResourceGroup -Name "" } | Should -Throw
        }

        It "Should handle special characters in names" {
            $validSpecialChars = @(
                "rg-test-123",      # Hyphens allowed
                "rg_test_456",      # Underscores allowed
                "RgTest789",        # Mixed case allowed
                "rg.test.10"        # Periods allowed for some resources
            )

            $invalidSpecialChars = @(
                "rg test",          # Spaces not allowed
                "rg@test",          # @ not allowed
                "rg#test",          # # not allowed
                "rg$test",          # $ not allowed
                "rg%test"           # % not allowed
            )

            Mock New-AzResourceGroup {
                param($Name)
                if ($Name -match '[\s@#$%&*+=/\[\]{}\\|<>?]') {
                    throw "Invalid characters in name"
                }
                return @{ ResourceGroupName = $Name }
            }

            foreach ($name in $validSpecialChars) {
                if ($name -notmatch '\.') {  # Skip period test for resource groups
                    $result = New-AzResourceGroup -Name $name
                    $result.ResourceGroupName | Should -Be $name
                }
            }

            foreach ($name in $invalidSpecialChars) {
                { New-AzResourceGroup -Name $name } | Should -Throw
            }
        }

        It "Should handle storage account naming restrictions" {
            # Storage accounts: 3-24 chars, lowercase letters and numbers only
            Mock New-AzStorageAccount {
                param($Name)
                if ($Name.Length -lt 3 -or $Name.Length -gt 24) {
                    throw "Storage account name must be between 3 and 24 characters"
                }
                if ($Name -match '[^a-z0-9]') {
                    throw "Storage account name must contain only lowercase letters and numbers"
                }
                return @{ StorageAccountName = $Name }
            }

            # Valid names
            $validNames = @("storage123", "a" * 3, "a" * 24, "test1234storage")
            foreach ($name in $validNames) {
                $result = New-AzStorageAccount -Name $name
                $result.StorageAccountName | Should -Be $name
            }

            # Invalid names
            $invalidNames = @("st", "a" * 25, "Storage123", "storage-123", "storage_123")
            foreach ($name in $invalidNames) {
                { New-AzStorageAccount -Name $name } | Should -Throw
            }
        }
    }
}

Describe "Disk Size and Storage Edge Cases" -Tags 'EdgeCase', 'Storage' {

    Context "Disk size boundary conditions" {
        BeforeAll {
            Mock-AzureContext
            Mock-Disk
        }

        It "Should handle minimum disk sizes" {
            # Minimum disk size is typically 1 GB
            $minSize = 1

            Mock New-AzDiskConfig {
                param($DiskSizeGB)
                if ($DiskSizeGB -lt 1) {
                    throw "Disk size must be at least 1 GB"
                }
                return @{ DiskSizeGB = $DiskSizeGB }
            }

            $result = New-AzDiskConfig -DiskSizeGB $minSize
            $result.DiskSizeGB | Should -Be $minSize

            # Test below minimum
            { New-AzDiskConfig -DiskSizeGB 0 } | Should -Throw
            { New-AzDiskConfig -DiskSizeGB -1 } | Should -Throw
        }

        It "Should handle maximum disk sizes" {
            # Maximum disk size for managed disks is 32,767 GB (32 TB)
            $maxSize = 32767

            Mock New-AzDiskConfig {
                param($DiskSizeGB)
                if ($DiskSizeGB -gt 32767) {
                    throw "Disk size cannot exceed 32767 GB"
                }
                return @{ DiskSizeGB = $DiskSizeGB }
            }

            $result = New-AzDiskConfig -DiskSizeGB $maxSize
            $result.DiskSizeGB | Should -Be $maxSize

            # Test above maximum
            { New-AzDiskConfig -DiskSizeGB 32768 } | Should -Throw
        }

        It "Should handle standard disk size tiers" {
            # Standard disk sizes: 4, 8, 16, 32, 64, 128, 256, 512, 1024, 2048, 4096, 8192, 16384, 32767
            $standardSizes = @(4, 8, 16, 32, 64, 128, 256, 512, 1024, 2048, 4096, 8192, 16384, 32767)

            Mock New-AzDiskConfig {
                param($DiskSizeGB)
                # In real Azure, non-standard sizes are rounded up to next tier
                $nextSize = $standardSizes | Where-Object { $_ -ge $DiskSizeGB } | Select-Object -First 1
                return @{
                    RequestedSize = $DiskSizeGB
                    ActualSize = $nextSize
                }
            }

            # Test size rounding
            $result = New-AzDiskConfig -DiskSizeGB 50
            $result.ActualSize | Should -Be 64

            $result = New-AzDiskConfig -DiskSizeGB 100
            $result.ActualSize | Should -Be 128

            $result = New-AzDiskConfig -DiskSizeGB 1000
            $result.ActualSize | Should -Be 1024
        }
    }

    Context "Storage account type edge cases" {

        It "Should handle all valid storage account types" {
            $validTypes = @(
                "Premium_LRS",
                "Premium_ZRS",
                "StandardSSD_LRS",
                "StandardSSD_ZRS",
                "Standard_LRS",
                "UltraSSD_LRS"
            )

            Mock New-AzDiskConfig {
                param($AccountType)
                if ($AccountType -notin $validTypes) {
                    throw "Invalid storage account type"
                }
                return @{ AccountType = $AccountType }
            }

            foreach ($type in $validTypes) {
                $result = New-AzDiskConfig -AccountType $type
                $result.AccountType | Should -Be $type
            }

            # Test invalid type
            { New-AzDiskConfig -AccountType "Invalid_Type" } | Should -Throw
        }

        It "Should handle zone-redundant storage limitations" {
            # ZRS is only available in certain regions
            $zrsRegions = @("East US", "East US 2", "West US 2", "West Europe", "North Europe")

            Mock New-AzDiskConfig {
                param($AccountType, $Location)
                if ($AccountType -like "*_ZRS" -and $Location -notin $zrsRegions) {
                    throw "ZRS not available in this region"
                }
                return @{ AccountType = $AccountType; Location = $Location }
            }

            # Valid ZRS region
            $result = New-AzDiskConfig -AccountType "Premium_ZRS" -Location "East US"
            $result.AccountType | Should -Be "Premium_ZRS"

            # Invalid ZRS region
            { New-AzDiskConfig -AccountType "Premium_ZRS" -Location "Brazil South" } | Should -Throw
        }
    }
}

Describe "Network and Connectivity Edge Cases" -Tags 'EdgeCase', 'Network' {

    Context "IP address validation" {

        It "Should validate IPv4 addresses" {
            $validIPs = @(
                "192.168.1.1",
                "10.0.0.1",
                "172.16.0.1",
                "8.8.8.8",
                "255.255.255.255",
                "0.0.0.0"
            )

            $invalidIPs = @(
                "256.1.1.1",
                "192.168.1",
                "192.168.1.1.1",
                "192.168.-1.1",
                "192.168.1.256",
                "not.an.ip.address"
            )

            foreach ($ip in $validIPs) {
                $ip -match '^(?:(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)$' | Should -Be $true
            }

            foreach ($ip in $invalidIPs) {
                $ip -match '^(?:(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)$' | Should -Be $false
            }
        }

        It "Should validate CIDR notation" {
            $validCIDRs = @(
                "192.168.1.0/24",
                "10.0.0.0/8",
                "172.16.0.0/12",
                "0.0.0.0/0",
                "192.168.1.128/25"
            )

            $invalidCIDRs = @(
                "192.168.1.0/33",
                "192.168.1.0/-1",
                "192.168.1.0/",
                "192.168.1.0",
                "192.168.1.0/abc"
            )

            foreach ($cidr in $validCIDRs) {
                $cidr -match '^(?:(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)/(?:3[0-2]|[1-2]?[0-9])$' | Should -Be $true
            }

            foreach ($cidr in $invalidCIDRs) {
                $cidr -match '^(?:(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)/(?:3[0-2]|[1-2]?[0-9])$' | Should -Be $false
            }
        }

        It "Should validate port numbers" {
            $validPorts = @(1, 80, 443, 3389, 8080, 65535)
            $invalidPorts = @(0, -1, 65536, 100000)

            foreach ($port in $validPorts) {
                ($port -ge 1 -and $port -le 65535) | Should -Be $true
            }

            foreach ($port in $invalidPorts) {
                ($port -ge 1 -and $port -le 65535) | Should -Be $false
            }
        }
    }
}

Describe "Concurrency and Rate Limit Edge Cases" -Tags 'EdgeCase', 'Concurrency' {

    Context "Parallel resource creation" {

        It "Should handle concurrent resource creation" {
            $resourceCount = 10
            $results = [System.Collections.Concurrent.ConcurrentBag[object]]::new()

            Mock New-AzResourceGroup {
                param($Name)
                Start-Sleep -Milliseconds (Get-Random -Minimum 10 -Maximum 50)
                return @{
                    ResourceGroupName = $Name
                    Created = Get-Date
                }
            }

            # Simulate parallel creation
            1..$resourceCount | ForEach-Object -Parallel {
                $result = New-AzResourceGroup -Name "concurrent-rg-$_"
                $using:results.Add($result)
            } -ThrottleLimit 5

            $results.Count | Should -Be $resourceCount
            $uniqueNames = $results | ForEach-Object { $_.ResourceGroupName } | Select-Object -Unique
            $uniqueNames.Count | Should -Be $resourceCount
        }

        It "Should handle API rate limiting" {
            $attemptCount = 0
            $throttleAfter = 3

            Mock Invoke-AzRestMethod {
                $script:attemptCount++
                if ($script:attemptCount -gt $throttleAfter -and $script:attemptCount -le ($throttleAfter + 2)) {
                    throw "429 - Too Many Requests"
                }
                return @{ StatusCode = 200 }
            }

            # Implement retry with exponential backoff
            $maxRetries = 5
            $retryCount = 0
            $success = $false

            while ($retryCount -lt $maxRetries -and -not $success) {
                try {
                    $result = Invoke-AzRestMethod
                    if ($result.StatusCode -eq 200) {
                        $success = $true
                    }
                } catch {
                    if ($_.Exception.Message -like "*429*") {
                        $retryCount++
                        $backoff = [Math]::Pow(2, $retryCount) * 100
                        Start-Sleep -Milliseconds $backoff
                    } else {
                        throw
                    }
                }
            }

            $success | Should -Be $true
            $script:attemptCount | Should -BeGreaterThan $throttleAfter
        }
    }
}

Describe "Data Validation and Sanitization Edge Cases" -Tags 'EdgeCase', 'Validation' {

    Context "Input sanitization" {

        It "Should handle SQL injection attempts in parameters" {
            $sqlInjectionAttempts = @(
                "'; DROP TABLE users; --",
                "1' OR '1'='1",
                "admin'--",
                "' OR 1=1--",
                "'; EXEC xp_cmdshell('dir'); --"
            )

            Mock New-AzSqlDatabase {
                param($DatabaseName)
                if ($DatabaseName -match "[';]|--|\bDROP\b|\bEXEC\b|\bOR\b.*=") {
                    throw "Invalid database name"
                }
                return @{ DatabaseName = $DatabaseName }
            }

            foreach ($attempt in $sqlInjectionAttempts) {
                { New-AzSqlDatabase -DatabaseName $attempt } | Should -Throw
            }

            # Valid name should work
            $validName = "TestDatabase123"
            $result = New-AzSqlDatabase -DatabaseName $validName
            $result.DatabaseName | Should -Be $validName
        }

        It "Should handle path traversal attempts" {
            $pathTraversalAttempts = @(
                "../../../etc/passwd",
                "..\\..\\..\\windows\\system32\\config\\sam",
                "../../../../../../../../etc/hosts",
                "file:///etc/passwd",
                "\\\\server\\share\\..\\..\\sensitive"
            )

            foreach ($path in $pathTraversalAttempts) {
                $path -match '\.\.[/\\]' | Should -Be $true
            }

            # Clean paths should not match
            $cleanPaths = @(
                "/home/user/data.txt",
                "C:\\Users\\Admin\\Documents\\file.txt",
                "./current/directory/file.txt"
            )

            foreach ($path in $cleanPaths) {
                $path -match '\.\.[/\\]' | Should -Be $false
            }
        }

        It "Should validate and sanitize email addresses" {
            $validEmails = @(
                "user@example.com",
                "firstname.lastname@company.co.uk",
                "admin+test@subdomain.example.org",
                "user123@test-domain.com"
            )

            $invalidEmails = @(
                "not-an-email",
                "@example.com",
                "user@",
                "user @example.com",
                "user@example",
                "user@.com",
                "user@@example.com"
            )

            $emailRegex = '^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$'

            foreach ($email in $validEmails) {
                $email -match $emailRegex | Should -Be $true
            }

            foreach ($email in $invalidEmails) {
                $email -match $emailRegex | Should -Be $false
            }
        }
    }
}