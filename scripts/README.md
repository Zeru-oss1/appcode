# Firebase Users Management Scripts

## Setup (አንድ ጊዜ ብቻ)

### 1. Service Account Key ማውረድ

1. Firebase Console ይክፈቱ: https://console.firebase.google.com
2. የእርስዎን project ይምረጡ (PayBirr)
3. ⚙️ **Project Settings** > **Service Accounts** ይሂዱ
4. **Generate New Private Key** ይጫኑ
5. የወረደውን JSON ፋይል ወደ project root ያስቀምጡ እና ስም ይቀይሩ: `serviceAccountKey.json`

**⚠️ አስፈላጊ:** `serviceAccountKey.json` በ `.gitignore` ውስጥ እንደሆነ ያረጋግጡ!

### 2. Dependencies Install ማድረግ

```powershell
cd c:\Users\DELL\Desktop\app\paybirr
npm install
```

## አጠቃቀም (Usage)

### ሁሉንም Users ማየት
```powershell
npm run users:list
```
ወይም
```powershell
node scripts/manage_users.js list
```

### የተገናኙ Users ብቻ ማየት
```powershell
npm run users:connected
```

### User Connection ማቋረጥ
```powershell
npm run users:disconnect <USER_ID>
```

**ምሳሌ:**
```powershell
npm run users:disconnect abc123xyz456
```

### User እንደገና ማገናኘት
```powershell
npm run users:reconnect <USER_ID>
```

### User ማጥፋት (Delete)
```powershell
npm run users:delete <USER_ID>
```

### ሁሉንም Employees በአንድ ጊዜ ማቋረጥ
```powershell
npm run users:disconnect-all-employees
```

## በ PowerShell Commands

### Firebase CLI Commands

```powershell
# Firebase login
firebase login

# Project ማዋቀር
firebase use --add

# Users export ማድረግ
firebase auth:export users.json

# User ማጥፋት
firebase auth:delete <USER_UID>
```

## Project Structure

```
paybirr/
├── scripts/
│   ├── manage_users.js          # Main script
│   └── README.md                # ይህ ፋይል
├── serviceAccountKey.json       # Firebase admin key (DON'T COMMIT!)
├── package.json                 # Node.js config
└── .gitignore                   # Should include serviceAccountKey.json
```

## Common Tasks

### Task 1: Employee ን Temporarily Disconnect ማድረግ
```powershell
# User ID ማግኘት
npm run users:list

# Connection ማቋረጥ
npm run users:disconnect <USER_ID>

# እንደገና ማገናኘት ከፈለጉ
npm run users:reconnect <USER_ID>
```

### Task 2: ሁሉንም Connected Users ማየት
```powershell
npm run users:connected
```

### Task 3: የተወሰነ Business ላይ ያሉ Employees ማቋረጥ
የ script ውስጥ `disconnectBusinessEmployees` function ይጠቀሙ።

## Troubleshooting

### Error: "Cannot find module 'firebase-admin'"
```powershell
npm install
```

### Error: "ENOENT: no such file or directory, open 'serviceAccountKey.json'"
Service account key ፋይል ማውረድ እና በ project root ያስቀምጡ።

### Error: "Insufficient permissions"
Service account key የእርስዎ መሆኑን እና permissions ኖሮት እንደሆነ ያረጋግጡ።
