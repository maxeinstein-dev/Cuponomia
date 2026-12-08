const STORAGE_KEY = 'cuponomia-site-language';

const translations = {
  'pt-BR': {
    eyebrow: 'Microsserviços orientados a eventos · Java 25 · Spring Boot 4 · Kafka',
    title: 'Cupons gerenciados num serviço e validados no checkout por outro.',
    lead: 'A gestão dos cupons e a validação no checkout ficam em serviços separados, cada um com o seu banco PostgreSQL. As mudanças viajam como eventos Kafka e o checkout responde a partir da própria cópia local dos cupons.',
    code: 'Código-fonte',
    guide: 'Guia da demo',
    meta: 'Projeto pessoal · a demo hospedada está fora do ar, a stack inteira sobe com um comando do Docker',
    flowTitle: 'Como um cupom circula',
    s1Title: '1. Serviço de gestão',
    s1Text: 'Cria, lista e desativa cupons. É a fonte da verdade e publica um evento sempre que um cupom muda.',
    s2Title: '2. Eventos Kafka',
    s2Text: 'Um módulo de contratos compartilhado define os eventos, e os dois serviços concordam no formato sem dividir banco.',
    s3Title: '3. Serviço de validação',
    s3Text:
      'Mantém uma projeção local dos cupons e registra cada uso, então o checkout responde sem chamar o serviço de gestão.',
    rulesTitle: 'Regras que moram no domínio',
    r1Title: 'Regras combináveis',
    r1Text:
      'Valor mínimo do pedido, data de validade, número máximo de usos e uso único por cliente são classes de regra separadas, combinadas em cada cupom.',
    r2Title: 'Livre do framework',
    r2Text:
      'Cupom, código do cupom e resultado da validação são objetos de domínio simples, isolados do Spring e da persistência, com camadas de interfaces, aplicação, domínio e infraestrutura.',
    r3Title: 'Testado e documentado',
    r3Text:
      '102 casos de teste com JUnit, Swagger UI com exemplos prontos e cupons de exemplo para os cenários válido, expirado e inativo.',
    runTitle: 'Rode localmente',
    runText: 'Com o Docker instalado, suba os dois serviços, o Kafka e os dois bancos:',
    runMeta: 'Swagger de gestão em http://localhost:8081 · Swagger de validação em http://localhost:8082 · teste o cupom MAX50',
    by: 'Um projeto pessoal de',
  },
};

const TITLES = {
  en: 'Cuponomia — event-driven coupon microservices',
  'pt-BR': 'Cuponomia — microsserviços de cupons orientados a eventos',
};

const originals = new Map();
document.querySelectorAll('[data-i18n]').forEach((el) => originals.set(el, el.textContent));

const apply = (language) => {
  const isPt = language === 'pt-BR';
  const dict = translations['pt-BR'];
  document.documentElement.lang = isPt ? 'pt-BR' : 'en';
  document.title = TITLES[isPt ? 'pt-BR' : 'en'];
  document.querySelectorAll('[data-i18n]').forEach((el) => {
    el.textContent = (isPt && dict[el.dataset.i18n]) || originals.get(el);
  });
  document.querySelectorAll('[data-lang]').forEach((b) => {
    b.setAttribute('aria-pressed', String(b.dataset.lang === (isPt ? 'pt-BR' : 'en')));
  });
};

const readStored = () => {
  try {
    return localStorage.getItem(STORAGE_KEY);
  } catch {
    return null;
  }
};

document.querySelectorAll('[data-lang]').forEach((button) => {
  button.addEventListener('click', () => {
    apply(button.dataset.lang);
    try {
      localStorage.setItem(STORAGE_KEY, button.dataset.lang);
    } catch {
      // Storage may be blocked; switching still works for this visit.
    }
  });
});

const stored = readStored();
apply(stored || (navigator.language && navigator.language.startsWith('pt') ? 'pt-BR' : 'en'));
