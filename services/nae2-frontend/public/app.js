(function init(){
  const token = localStorage.getItem('token');
  const username = localStorage.getItem('username');

  if(!token){
    window.location.href = 'login.html';
    return;
  }

  // Display user info in navbar (if element exists)
  const userInfoElement = document.getElementById('user-info');
  if(username && userInfoElement){
    userInfoElement.textContent = `Welcome, ${username}`;
  }

  // Display user info in chat header
  const userDisplay = document.getElementById('user-display');
  if(userDisplay){
    if(username){
      userDisplay.textContent = `User: ${username}`;
    } else {
      userDisplay.textContent = 'Guest';
    }
  }

  // Load user details
  loadUserInfo();

  // Hide loading indicator
  setTimeout(() => {
    const loadingElement = document.getElementById('loading-initial');
    if (loadingElement) {
      loadingElement.classList.add('hidden');
    }
  }, 1000);
})();

async function loadUserInfo(){
  try {
    const token = localStorage.getItem('token');
    const res = await fetch('/api/me', {
      headers: {
        'Authorization': `Bearer ${token}`,
        'Content-Type': 'application/json'
      }
    });

    if(res.ok){
      const user = await res.json();
      // Update navbar with more detailed info (if element exists)
      const userInfoElement = document.getElementById('user-info');
      if(userInfoElement){
        userInfoElement.innerHTML = `
          <i class="fas fa-user-circle me-1"></i>${user.username}
        `;
      }

      // Update chat header
      const userDisplayElement = document.getElementById('user-display');
      if(userDisplayElement){
        userDisplayElement.textContent = `${user.username}`;
      }
    } else {
      console.warn('Failed to load user information:', res.status);
      // Still show basic username if available
      const username = localStorage.getItem('username');
      if(username){
        const userInfoElement = document.getElementById('user-info');
        const userDisplayElement = document.getElementById('user-display');
        
        if(userInfoElement){
          userInfoElement.innerHTML = `<i class="fas fa-user-circle me-1"></i>${username}`;
        }
        if(userDisplayElement){
          userDisplayElement.textContent = `${username}`;
        }
      }
    }
  } catch (error) {
    console.warn('Network error loading user info:', error);
    // Show basic username on error
    const username = localStorage.getItem('username');
    if(username){
      const userInfoElement = document.getElementById('user-info');
      const userDisplayElement = document.getElementById('user-display');
      
      if(userInfoElement){
        userInfoElement.innerHTML = `<i class="fas fa-user-circle me-1"></i>${username}`;
      }
      if(userDisplayElement){
        userDisplayElement.textContent = `${username}`;
      }
    }
  }
}

async function sendMessage(){
  const input = document.getElementById('user-input');
  const sendButton = document.getElementById('send-button');
  const message = input.value.trim();

  if(!message){
    showError('Please enter a message');
    return;
  }

  const token = localStorage.getItem('token');
  if(!token){
    showError('Authentication required. Please login again.');
    setTimeout(() => {
      window.location.href = 'login.html';
    }, 2000);
    return;
  }

  // Add user message
  addMessage('user', message);
  input.value = '';
  input.style.height = 'auto';

  // Show typing indicator
  const typingIndicator = addTypingIndicator();

  // Disable input and button
  input.disabled = true;
  sendButton.disabled = true;
  sendButton.innerHTML = '<div class="animate-spin h-5 w-5 border-b-2 border-white rounded-full"></div>';

  try {
    // Get user ID from localStorage or generate one
    const userId = localStorage.getItem('userId') || Date.now().toString();
    if (!localStorage.getItem('userId')) {
      localStorage.setItem('userId', userId);
    }

    // Call the local frontend API which proxies to gateway
    const res = await fetch('/api/chat', {
      method:'POST',
      headers:{
        'Authorization': `Bearer ${token}`,
        'Content-Type':'application/json'
      },
      body: JSON.stringify({ 
        message,
        user_id: userId,
        conversation_id: localStorage.getItem('conversationId') || null,
        stream: false
      })
    });

    const data = await res.json();

    // Remove typing indicator
    removeTypingIndicator(typingIndicator);

    if(res.ok){
      // Store conversation ID for future messages
      if (data.conversation_id) {
        localStorage.setItem('conversationId', data.conversation_id);
      }

      // Handle response (supports both 'reply' and 'response' fields)
      const aiResponse = data.response || data.reply || 'No response received';
      addMessage('ai', aiResponse);

      // Show enhanced metadata
      if(data.tokens_used){
        console.log(`AI Response: ${data.tokens_used} tokens used`);
      }
      if(data.cost_usd){
        console.log(`Cost: $${data.cost_usd.toFixed(4)}`);
      }
      if(data.model){
        console.log(`Model: ${data.model} (${data.provider})`);
      }
      if(data.processing_time_seconds){
        console.log(`Processing time: ${data.processing_time_seconds.toFixed(2)}s`);
      }
    } else {
      if(res.status === 401 || res.status === 403){
        showError('Session expired. Please login again.');
        setTimeout(() => {
          logout();
        }, 2000);
      } else if(res.status === 503){
        showError('AI service is currently unavailable. Please try again later.');
      } else {
        showError(data.error || 'Failed to send message');
      }
    }
  } catch (error) {
    // Remove typing indicator on error
    removeTypingIndicator(typingIndicator);
    showError('Network error. Please check your connection and try again.');
  } finally {
    // Re-enable input and button
    input.disabled = false;
    sendButton.disabled = false;
    sendButton.innerHTML = `<svg class="w-5 h-5" fill="none" stroke="currentColor" viewBox="0 0 24 24" xmlns="http://www.w3.org/2000/svg"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M14 5l7 7m0 0l-7 7m7-7H3"></path></svg>`;
    input.focus();
  }
}

function addMessage(role, content){
  const messageContainer = document.getElementById('message-container');
  const chatHistory = document.getElementById('chat-history');

  if (!messageContainer) return;

  // Check scroll state before adding message
  const shouldScroll = chatHistory.scrollHeight - chatHistory.scrollTop === chatHistory.clientHeight;

  const isUser = role === 'user';
  const containerClasses = isUser ? 'justify-end' : 'justify-start';
  const bubbleClasses = isUser
    ? 'bg-blue-600 text-white rounded-xl rounded-tr-none shadow-md'
    : 'bg-gray-100 text-gray-800 rounded-xl rounded-tl-none shadow-sm';
  
  // Icons for user and AI
  const userIcon = `<div class="p-1.5 bg-blue-500 rounded-full text-white w-7 h-7 flex items-center justify-center text-xs font-semibold flex-shrink-0">U</div>`;
  const aiIcon = `<svg class="w-7 h-7 text-gray-500 flex-shrink-0" fill="currentColor" viewBox="0 0 20 20" xmlns="http://www.w3.org/2000/svg"><path d="M10 2a8 8 0 100 16 8 8 0 000-16zM5 9a1 1 0 011-1h8a1 1 0 110 2H6a1 1 0 01-1-1zm3 4a1 1 0 100 2h4a1 1 0 100-2H8z"></path></svg>`;

  const messageHtml = `
    <div class="flex ${containerClasses} mb-4">
      ${!isUser ? aiIcon : ''}
      <div class="flex flex-col max-w-[80%] ${isUser ? 'items-end' : 'items-start'} ${isUser ? 'mr-2' : 'ml-2'}">
        <div class="p-3 ${bubbleClasses} whitespace-pre-wrap">
          ${content}
        </div>
        <span class="text-xs text-gray-400 mt-1">${new Date().toLocaleTimeString()}</span>
      </div>
      ${isUser ? userIcon : ''}
    </div>
  `;

  messageContainer.insertAdjacentHTML('beforeend', messageHtml);

  // Scroll to bottom if it was already at the bottom
  if (shouldScroll) {
    setTimeout(() => {
      chatHistory.scrollTop = chatHistory.scrollHeight;
    }, 100);
  }
}

function addTypingIndicator(){
  const messageContainer = document.getElementById('message-container');
  const chatHistory = document.getElementById('chat-history');

  if (!messageContainer) return null;

  const indicatorDiv = document.createElement('div');
  indicatorDiv.className = 'flex justify-start mb-4 typing-indicator';
  indicatorDiv.id = 'typing-indicator';

  indicatorDiv.innerHTML = `
    <svg class="w-6 h-6 text-gray-500 flex-shrink-0 mr-2 mt-1" fill="currentColor" viewBox="0 0 20 20" xmlns="http://www.w3.org/2000/svg">
      <path d="M10 2a8 8 0 100 16 8 8 0 000-16zM5 9a1 1 0 011-1h8a1 1 0 110 2H6a1 1 0 01-1-1zm3 4a1 1 0 100 2h4a1 1 0 100-2H8z"></path>
    </svg>
    <div class="flex flex-col max-w-[80%] items-start mr-2">
      <div class="p-3 bg-gray-100 text-gray-800 rounded-xl shadow-sm rounded-tl-none">
        <div class="flex items-center space-x-1">
          <div class="animate-bounce h-2 w-2 bg-gray-400 rounded-full"></div>
          <div class="animate-bounce h-2 w-2 bg-gray-400 rounded-full" style="animation-delay: 0.1s"></div>
          <div class="animate-bounce h-2 w-2 bg-gray-400 rounded-full" style="animation-delay: 0.2s"></div>
        </div>
      </div>
      <span class="text-xs text-gray-400 mt-1">AI is thinking...</span>
    </div>
  `;

  messageContainer.appendChild(indicatorDiv);

  // Scroll to show typing indicator
  setTimeout(() => {
    chatHistory.scrollTop = chatHistory.scrollHeight;
  }, 100);

  return indicatorDiv;
}

function removeTypingIndicator(indicator){
  if(indicator && indicator.parentNode){
    indicator.parentNode.removeChild(indicator);
  }
}

function showError(message){
  const errorDiv = document.getElementById('error-message');
  const errorText = errorDiv.querySelector('.error-text') || errorDiv;

  errorDiv.innerHTML = `<span class="error-text">${message}</span>`;
  errorDiv.classList.remove('hidden');

  // Auto-hide after 8 seconds
  setTimeout(() => {
    errorDiv.classList.add('hidden');
  }, 8000);
}

function logout(){
  localStorage.removeItem('token');
  localStorage.removeItem('username');
  window.location.href = 'login.html';
}

// Handle Enter key press
function handleKeyPress(event) {
  if (event.key === 'Enter' && !event.shiftKey) {
    event.preventDefault();
    sendMessage();
  }
}

// Auto-expand textarea
function autoExpand(field) {
  field.style.height = 'auto';
  field.style.height = (field.scrollHeight) + 'px';
}

// Enter key support for chat input
document.addEventListener('DOMContentLoaded', function(){
  const input = document.getElementById('user-input');
  if(input){
    input.addEventListener('keypress', handleKeyPress);
    setTimeout(() => input.focus(), 100);
  }

  // Hide loading spinner and show welcome message
  const loadingElement = document.getElementById('loading-initial');
  if (loadingElement) {
    loadingElement.classList.add('hidden');
  }

  // Add welcome message
  const aiIcon = `<svg class="w-7 h-7 text-gray-500 flex-shrink-0" fill="currentColor" viewBox="0 0 20 20" xmlns="http://www.w3.org/2000/svg"><path d="M10 2a8 8 0 100 16 8 8 0 000-16zM5 9a1 1 0 011-1h8a1 1 0 110 2H6a1 1 0 01-1-1zm3 4a1 1 0 100 2h4a1 1 0 100-2H8z"></path></svg>`;
  
  const welcomeHtml = `
    <div class="flex justify-start mb-4">
      ${aiIcon}
      <div class="flex flex-col max-w-[80%] items-start ml-2">
        <div class="p-3 bg-gray-100 text-gray-800 rounded-xl rounded-tl-none shadow-sm whitespace-pre-wrap">
Hello! I'm NAE-2, your AI venture capital analyst powered by OpenAI GPT-4. 

I can help you with:
• Startup evaluation and due diligence
• Market trend analysis
• Funding strategy recommendations
• Investment opportunity assessment

All systems are operational with live AI integration. How can I assist you today?
        </div>
        <span class="text-xs text-gray-400 mt-1">${new Date().toLocaleTimeString()}</span>
      </div>
    </div>
  `;

  const messageContainer = document.getElementById('message-container');
  if (messageContainer) {
    messageContainer.insertAdjacentHTML('beforeend', welcomeHtml);
  }
});
