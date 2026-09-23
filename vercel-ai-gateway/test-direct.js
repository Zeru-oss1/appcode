import dotenv from 'dotenv'

dotenv.config()

const apiKey = process.env.VERCEL_AI_GATEWAY_API_KEY

async function test() {
  try {
    console.log('🚀 Testing API Gateway with fetch...')
    console.log('🔑 API Key:', apiKey ? apiKey.substring(0, 10) + '...' : 'Missing')
    
    const response = await fetch('https://api.vercel.com/v1/chat/completions', {
      method: 'POST',
      headers: {
        'Authorization': `Bearer ${apiKey}`,
        'Content-Type': 'application/json'
      },
      body: JSON.stringify({
        model: 'anthropic/claude-opus-5',
        messages: [{ role: 'user', content: 'Say hello!' }]
      })
    })

    const data = await response.json()
    
    console.log('📡 Response status:', response.status)
    
    if (response.ok) {
      console.log('✅ Success!')
      console.log('Response:', data.choices[0].message.content)
    } else {
      console.log('❌ Error from API:')
      console.log(JSON.stringify(data, null, 2))
    }
  } catch (error) {
    console.log('❌ Network Error:', error.message)
    console.log('Hint: Check your proxy/firewall settings')
  }
}

test()
