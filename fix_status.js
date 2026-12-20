var fs = require('fs');
var c = fs.readFileSync('stock-management-system.html', 'utf8');
// Add status: 'pending' to createStockRegisterEntry
// The line is: verifiedBy: (getUser() && getUser().name) || ''
// We need to add status: 'pending', after the sciData line
var search = 'sciData: f.sciData || {},';
var replace = 'sciData: f.sciData || {}, status: "pending",';
c = c.replace(search, replace);
if (c.replace(search, replace).length < c.length) {
    fs.writeFileSync('stock-management-system.html', c);
    console.log('Added status: pending to createStockRegisterEntry');
} else {
    console.log('Pattern not found, trying alternative');
    // Try alternative pattern
    search = 'sciData: f.sciData || {}';
    replace = 'sciData: f.sciData || {}, status: "pending",';
    c = c.replace(search, replace);
    fs.writeFileSync('stock-management-system.html', c);
    console.log('Added status: pending (alternative)');
}