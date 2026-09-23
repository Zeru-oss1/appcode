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
  const claudeModels = [
    // Claude 4.6 variants
    'anthropic/claude-sonnet-4.6',
    'anthropic/claude-opus-4.6',
    'anthropic/claude-4.6-sonnet',
    'anthropic/claude-4.6-opus',
    
    // Claude Sonnet variations
    'anthropic/claude-sonnet-4',
    'anthropic/claude-4-sonnet',
    'anthropic/claude-sonnet-v4',
    
    // Claude Opus variations
    'anthropic/claude-opus-4',
    'anthropic/claude-4-opus',
    'anthropic/claude-opus-v4',
    
    // Latest Claude 3.x
    'anthropic/claude-3.5-sonnet',
    'anthropic/claude-3-5-sonnet',
    'anthropic/claude-3.5-opus',
    'anthropic/claude-3-opus',
    'anthropic/claude-3-sonnet',
    
    // Known working
    'anthropic/claude-opus-5',
    'anthropic/claude-sonnet-4'
  ]

  console.log('🔍 Testing Claude models (Sonnet 4.6 & Opus 4.6)...\n')
  console.log('═'.repeat(60))
  
  let working = []
  for (const model of claudeModels) {
    const result = await testModel(model)
    if (result) working.push(model)
  }

  console.log('\n\n' + '═'.repeat(60))
  console.log('📊 WORKING CLAUDE MODELS:')
  console.log('═'.repeat(60))
  if (working.length === 0) {
    console.log('❌ No Claude models work with free tier')
  } else {
    working.forEach(m => console.log(`✅ ${m}`))
  }
  
  console.log(`\n✅ Total working: ${working.length}/${claudeModels.length}`)
}

test()
