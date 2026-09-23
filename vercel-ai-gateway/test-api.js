import dotenv from 'dotenv'

dotenv.config()

const apiKey = process.env.VERCEL_AI_GATEWAY_API_KEY

console.log('API Key loaded:', apiKey ? '✅' : '❌')
console.log('Key format:', apiKey ? apiKey.substring(0, 10) + '...' : 'None')
console.log('Key prefix:', apiKey ? apiKey.substring(0, 4) : 'None')

if (apiKey && apiKey.startsWith('vck_')) {
  console.log('✅ Vercel AI Gateway key format is correct!')
} else {
  console.log('❌ Key format incorrect. Should start with "vck_"')
}
