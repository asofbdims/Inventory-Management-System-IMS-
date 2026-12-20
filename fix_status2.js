var fs = require('fs');
var c = fs.readFileSync('stock-management-system.html', 'utf8');
// Replace the sciData line with sciData + status: pending
var search = 'sciData: f.sciData || {},';
var replace = 'sciData: f.sciData || {}, status: "pending",';
var newContent = c.replace(search, replace);
if (newContent.length !== c.length) {
  fs.writeFileSync('stock-management-system.html', newContent);
  console.log('Successfully added status: pending to createStockRegisterEntry');
} else {
  console.log('Pattern not found, trying alternative');
  // Try alternative: look for the verifiedBy line and add status after it
  search2 = 'verifiedBy: (getUser() && getUser().name) || \'\'';
  replace2 = 'verifiedBy: (getUser() && getUser().name) || \'\", status: \"pending\"';
  var newContent2 = c.replace(search2, replace2);
  if (newContent2.length !== c.length) {
    fs.writeFileSync('stock-management-system.html', newContent2);
    console.log('Added status after verifiedBy');
  } else {
    console.log('Alternative pattern not found either');
  }
}