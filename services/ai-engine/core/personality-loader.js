const yaml = require('js-yaml');
const fs = require('fs');
const path = require('path');

class PersonalityLoader {
  constructor() {
    this.config = null;
    this.marketIntelligence = null;
    this.systemPrompt = null;
    this.loadConfigurations();
  }

  loadConfigurations() {
    const basePath = path.join(__dirname, '../../../specialization-packs/vc-advisor');
    
    try {
      // Load personality config
      this.config = yaml.load(
        fs.readFileSync(path.join(basePath, 'personality-enhanced.yaml'), 'utf8')
      );
      
      // Load market intelligence
      this.marketIntelligence = yaml.load(
        fs.readFileSync(path.join(basePath, 'market-intelligence.yaml'), 'utf8')
      );
      
      // Load system prompt template
      this.systemPrompt = fs.readFileSync(
        path.join(basePath, 'prompts/system-prompt-enhanced.txt'),
        'utf8'
      );
      
      console.log('✅ Personality configurations loaded from specialization pack');
    } catch (error) {
      console.error('❌ Error loading personality configs:', error.message);
      // Fallback to basic mode
      this.config = { identity: { name: 'NEXTA' } };
      this.marketIntelligence = { sectors: {} };
      this.systemPrompt = 'You are NEXTA, a VC investment expert.';
    }
  }

  getSystemPrompt(userProfile) {
    let prompt = this.systemPrompt;
    
    // Replace placeholders
    const replacements = {
      '{{user_name}}': userProfile?.first_name || 'User',
      '{{user_title}}': userProfile?.preferred_title || '',
      '{{user_sector}}': userProfile?.specialization_sector || 'general',
      '{{user_stage}}': userProfile?.specialization_stage || 'all',
      '{{user_region}}': userProfile?.specialization_region || 'MENA',
      '{{conversation_count}}': userProfile?.conversation_count || 0,
      '{{last_topic}}': userProfile?.last_topic || 'N/A',
      '{{custom_notes}}': userProfile?.custom_notes || ''
    };
    
    Object.entries(replacements).forEach(([key, value]) => {
      prompt = prompt.replace(new RegExp(key.replace(/[{}]/g, '\\$&'), 'g'), value);
    });
    
    return prompt;
  }

  getSectorKnowledge(sector) {
    return this.marketIntelligence?.sectors?.[sector] || null;
  }

  detectDialect(text) {
    if (!this.config?.language?.dialects) return 'msa';
    
    if (text.match(/إزيك|عامل إيه|أوي|دي|ده/i)) return 'egyptian';
    if (text.match(/شلونك|شنو|هسع|وين/i)) return 'gulf';
    if (text.match(/كيفك|شو|منيح|هيك/i)) return 'levantine';
    
    return 'msa';
  }

  getResponseLength(questionComplexity) {
    const guidelines = this.config?.response_length || {
      simple_question: { words: [50, 150] },
      medium_question: { words: [150, 300] },
      complex_question: { words: [300, 500] }
    };
    
    if (questionComplexity === 'simple') return guidelines.simple_question;
    if (questionComplexity === 'medium') return guidelines.medium_question;
    if (questionComplexity === 'complex') return guidelines.complex_question;
    
    return guidelines.medium_question;
  }
}

module.exports = new PersonalityLoader();
