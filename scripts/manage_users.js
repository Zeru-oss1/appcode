/**
 * Firebase Users Management Script
 * በ Terminal ወይም PowerShell ላይ users ን ለማስተዳደር
 * 
 * Commands:
 * node scripts/manage_users.js list           - ሁሉንም users ማየት
 * node scripts/manage_users.js disconnect <uid>  - User connection ማቋረጥ
 * node scripts/manage_users.js reconnect <uid>   - User እንደገና ማገናኘት
 * node scripts/manage_users.js delete <uid>      - User ማጥፋት
 * node scripts/manage_users.js list-connected    - የተገናኙ users ማየት
 */

const admin = require('firebase-admin');
const serviceAccount = require('../serviceAccountKey.json');

// Firebase Admin SDK initialize
admin.initializeApp({
  credential: admin.credential.cert(serviceAccount)
});

const auth = admin.auth();
const firestore = admin.firestore();

// Command line arguments
const command = process.argv[2];
const userId = process.argv[3];

async function listAllUsers() {
  console.log('\n📋 የFirebase Authentication Users ዝርዝር:\n');
  
  try {
    const listUsersResult = await auth.listUsers();
    
    listUsersResult.users.forEach((userRecord, index) => {
      console.log(`${index + 1}. User ID: ${userRecord.uid}`);
      console.log(`   Email: ${userRecord.email || 'N/A'}`);
      console.log(`   Phone: ${userRecord.phoneNumber || 'N/A'}`);
      console.log(`   Created: ${userRecord.metadata.creationTime}`);
      console.log(`   Last Sign In: ${userRecord.metadata.lastSignInTime || 'Never'}`);
      console.log(`   Disabled: ${userRecord.disabled}`);
      console.log('---');
    });
    
    console.log(`\n✅ Total Users: ${listUsersResult.users.length}\n`);
  } catch (error) {
    console.error('❌ Error listing users:', error);
  }
}

async function listConnectedUsers() {
  console.log('\n🔗 የተገናኙ Users:\n');
  
  try {
    const snapshot = await firestore.collection('users')
      .where('isConnected', '==', true)
      .get();
    
    if (snapshot.empty) {
      console.log('📭 ምንም የተገናኘ user የለም።\n');
      return;
    }
    
    snapshot.forEach((doc, index) => {
      const data = doc.data();
      console.log(`${index + 1}. User ID: ${doc.id}`);
      console.log(`   Name: ${data.fullName || 'N/A'}`);
      console.log(`   Phone: ${data.phoneNumber || 'N/A'}`);
      console.log(`   Role: ${data.role || 'N/A'}`);
      console.log(`   Last Seen: ${data.lastSeen?.toDate() || 'N/A'}`);
      console.log('---');
    });
    
    console.log(`\n✅ Connected Users: ${snapshot.size}\n`);
  } catch (error) {
    console.error('❌ Error listing connected users:', error);
  }
}

async function disconnectUser(uid) {
  if (!uid) {
    console.error('❌ User ID አስፈልጋል! Usage: node manage_users.js disconnect <USER_ID>');
    return;
  }
  
  console.log(`\n🔌 User ${uid} connection በመቋረጥ ላይ...\n`);
  
  try {
    // Firestore ላይ connection status ማሻሻል
    await firestore.collection('users').doc(uid).update({
      isConnected: false,
      forceLogout: true,
      disconnectedAt: admin.firestore.FieldValue.serverTimestamp(),
      lastSeen: admin.firestore.FieldValue.serverTimestamp(),
    });
    
    console.log('✅ User successfully disconnected!');
    console.log('📱 User በሚቀጥለው login attempt አዲስ login ማድረግ ይኖርበታል።\n');
  } catch (error) {
    console.error('❌ Error disconnecting user:', error);
  }
}

async function reconnectUser(uid) {
  if (!uid) {
    console.error('❌ User ID አስፈልጋል! Usage: node manage_users.js reconnect <USER_ID>');
    return;
  }
  
  console.log(`\n🔗 User ${uid} እንደገና በማገናኘት ላይ...\n`);
  
  try {
    await firestore.collection('users').doc(uid).update({
      isConnected: true,
      forceLogout: false,
      reconnectedAt: admin.firestore.FieldValue.serverTimestamp(),
      lastSeen: admin.firestore.FieldValue.serverTimestamp(),
    });
    
    console.log('✅ User successfully reconnected!\n');
  } catch (error) {
    console.error('❌ Error reconnecting user:', error);
  }
}

async function deleteUser(uid) {
  if (!uid) {
    console.error('❌ User ID አስፈልጋል! Usage: node manage_users.js delete <USER_ID>');
    return;
  }
  
  console.log(`\n🗑️  User ${uid} በማጥፋት ላይ...\n`);
  
  try {
    // Firebase Authentication ላይ ማጥፋት
    await auth.deleteUser(uid);
    
    // Firestore ላይ ማጥፋት
    await firestore.collection('users').doc(uid).delete();
    
    console.log('✅ User successfully deleted from both Authentication and Firestore!\n');
  } catch (error) {
    console.error('❌ Error deleting user:', error);
  }
}

async function disconnectAllEmployees() {
  console.log('\n⚠️  ሁሉንም Employees connection በመቋረጥ ላይ...\n');
  
  try {
    const snapshot = await firestore.collection('users')
      .where('role', '==', 'employee')
      .get();
    
    const batch = firestore.batch();
    
    snapshot.forEach((doc) => {
      batch.update(doc.ref, {
        isConnected: false,
        forceLogout: true,
        disconnectedAt: admin.firestore.FieldValue.serverTimestamp(),
      });
    });
    
    await batch.commit();
    
    console.log(`✅ ${snapshot.size} employees disconnected successfully!\n`);
  } catch (error) {
    console.error('❌ Error disconnecting employees:', error);
  }
}

// Main execution
(async () => {
  switch (command) {
    case 'list':
      await listAllUsers();
      break;
      
    case 'list-connected':
      await listConnectedUsers();
      break;
      
    case 'disconnect':
      await disconnectUser(userId);
      break;
      
    case 'reconnect':
      await reconnectUser(userId);
      break;
      
    case 'delete':
      await deleteUser(userId);
      break;
      
    case 'disconnect-all-employees':
      await disconnectAllEmployees();
      break;
      
    default:
      console.log(`
📚 Available Commands:

  node scripts/manage_users.js list                      - ሁሉንም users ማየት
  node scripts/manage_users.js list-connected            - የተገናኙ users ማየት
  node scripts/manage_users.js disconnect <user_id>      - User connection ማቋረጥ
  node scripts/manage_users.js reconnect <user_id>       - User እንደገና ማገናኘት
  node scripts/manage_users.js delete <user_id>          - User ማጥፋት
  node scripts/manage_users.js disconnect-all-employees  - ሁሉንም employees ማቋረጥ

Example:
  node scripts/manage_users.js disconnect abc123xyz456
      `);
  }
  
  process.exit(0);
})();
