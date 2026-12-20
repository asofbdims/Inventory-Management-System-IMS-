var fs = require('fs');
var c = fs.readFileSync('stock-management-system.html', 'utf8');
// Find the createStockRegisterEntry function and add status: 'pending'
// The line with verifiedBy
var search = 'verifiedBy: (getUser() && getUser().name) || \'\'';
var replace = 'verifiedBy: (getUser() && getUser().name) || \'\", status: \"pending\"';
c = c.replace(search, replace);
fs.writeFileSync('stock-management-system.html', c);
console.log('Done modifying createStockRegisterEntry');
"