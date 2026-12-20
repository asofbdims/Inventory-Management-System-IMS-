$r = Invoke-WebRequest -Uri 'https://inventory-management-system-ims-self.vercel.app/' -Headers @{'Cache-Control'='no-cache';'Pragma'='no-cache'}
$c = $r.Content
if ($c.Contains('Cannot read properties')) { 
    Write-Output "ERROR: " + ($c.CountMatch('Cannot read properties'))
} else { 
    Write-Output "OK: No error"
}