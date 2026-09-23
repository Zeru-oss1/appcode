import dotenv from 'dotenv'
import { generateText } from 'ai'
import { createOpenAI } from '@ai-sdk/openai'

dotenv.config()

const client = createOpenAI({
  apiKey: process.env.VERCEL_AI_GATEWAY_API_KEY,
  baseURL: 'https://ai-gateway.vercel.sh/v1'
})

async function testModel(modelName) {
  try {
    console.log(`\n🧪 Testing ${modelName}...`)
    
    const result = await generateText({
      model: client(modelName),
      prompt: 'Say hi in one word',
      maxTokens: 20
    })

    console.log(`✅ ${modelName} WORKS!`)
    console.log(`Response: ${result.text}`)
    return true
  } catch (error) {
    console.log(`❌ ${modelName} FAILED: ${error.message}`)
    return false
  }
}

async function test() {
  const gptModels = [
    // GPT-5 Series
    'openai/gpt-5',
    'openai/gpt-5-mini',
    'openai/gpt-5-turbo',
    'openai/gpt-5.6-sol',
    'openai/gpt-5-sol',
    'openai/gpt-5.5',
    
    // GPT-4 Series
    'openai/gpt-4o',
    'openai/gpt-4o-mini',
    'openai/gpt-4-turbo',
    'openai/gpt-4',
    'openai/gpt-4-turbo-preview',
    'openai/gpt-4-vision-preview',
    'openai/gpt-4-32k',
    'openai/gpt-4-0125-preview',
    'openai/gpt-4-1106-preview',
    
    // o1 Series (Reasoning models)
    'openai/o1',
    'openai/o1-preview',
    'openai/o1-mini',
    'openai/o3',
    'openai/o3-mini',
    
    // GPT-3.5 Series
    'openai/gpt-3.5-turbo',
    'openai/gpt-3.5-turbo-16k',
    'openai/gpt-3.5-turbo-0125',
    'openai/gpt-3.5-turbo-1106',
    
    // Special variants
    'openai/chatgpt-4o-latest',
    'openai/gpt-4o-2024-08-06',
    'openai/gpt-4o-2024-05-13',
    'openai/gpt-4o-mini-2024-07-18'
  ]

  console.log('🔍 Testing ALL GPT Models...\n')
  console.log('🔑 API Key loaded:', process.env.VERCEL_AI_GATEWAY_API_KEY ? '✅' : '❌')
  console.log('🌐 Endpoint: https://ai-gateway.vercel.sh/v1\n')
  console.log('═'.repeat(60))
  
  let working = []
  let paid = []
  let notFound = []
  
  for (const model of gptModels) {
    const result = await testModel(model)
    if (result) {
      working.push(model)
    } else {
      // Check if it's a "not found" or "paid only" error from console output
    }
  }

  console.log('\n\n' + '═'.repeat(60))
  console.log('📊 WORKING GPT MODELS (FREE):')
  console.log('═'.repeat(60))
  if (working.length === 0) {
    console.log('❌ No working models found')
  } else {
    working.forEach((m, i) => console.log(`${i + 1}. ✅ ${m}`))
  }
  
  console.log('\n' + '═'.repeat(60))
  console.log('⭐ RECOMMENDED GPT MODELS:')
  console.log('═'.repeat(60))
  
  const recommendations = [
    { model: 'openai/gpt-5', desc: '🏆 Latest & Best - GPT-5' },
    { model: 'openai/gpt-5-mini', desc: '⚡ Fastest GPT-5' },
    { model: 'openai/o1', desc: '🧠 Best for Complex Reasoning' },
    { model: 'openai/gpt-4o', desc: '💪 Most Powerful GPT-4' },
    { model: 'openai/gpt-4o-mini', desc: '💨 Fast & Affordable' },
    { model: 'openai/gpt-3.5-turbo', desc: '💰 Cheapest & Fast' }
  ]
  
  recommendations.forEach(rec => {
    if (working.includes(rec.model)) {
      console.log(`   ✅ ${rec.model} - ${rec.desc}`)
    }
  })
  
  console.log('\n' + '═'.repeat(60))
  console.log(`✅ Total working models: ${working.length}/${gptModels.length}`)
  console.log('═'.repeat(60))
}

test()
