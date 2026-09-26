import { v0 } from 'v0-sdk'
import dotenv from 'dotenv'

// Load environment variables
dotenv.config()

async function generateApp() {
  try {
    console.log('Creating app with v0...')
    console.log('API Key loaded:', process.env.V0_API_KEY ? '✅' : '❌')
    
    // Create a new chat
    const chat = await v0.chats.create({
      message: 'Build a todo app with React and TypeScript'
    })
    
    console.log('✅ App created!')
    console.log('Chat ID:', chat.id)
    console.log('Web URL:', chat.webUrl)
    console.log('Preview URL:', chat.latestVersion?.demoUrl || 'Not ready yet')
    
  } catch (error) {
    console.error('❌ Error:', error.message)
    if (error.status) {
      console.error('Status:', error.status)
    }
  }
}

generateApp()
