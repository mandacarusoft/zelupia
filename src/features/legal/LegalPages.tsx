import type { ReactNode } from 'react';
import { Link } from 'react-router-dom';
import { FileText, ShieldCheck } from 'lucide-react';
import { LEGAL_COMPANY as C, LEGAL_UPDATED_AT, LEGAL_VERSION, legalHasPlaceholders } from '../../lib/legal';

type Section = { id: string; title: string; body: ReactNode };

function LegalDocument({
  icon,
  eyebrow,
  title,
  intro,
  sections,
}: {
  icon: ReactNode;
  eyebrow: string;
  title: string;
  intro: ReactNode;
  sections: Section[];
}) {
  return (
    <article className="legal-page">
      <header className="legal-header">
        <span className="future-icon">{icon}</span>
        <span className="eyebrow">{eyebrow}</span>
        <h1>{title}</h1>
        <p className="legal-meta">
          Versão {LEGAL_VERSION} · Última atualização: {LEGAL_UPDATED_AT}
        </p>
        {legalHasPlaceholders() && (
          <div className="notice error" role="note">
            Rascunho: preencha os dados da empresa em <code>src/lib/legal.ts</code> e revise o texto com um advogado
            antes de publicar.
          </div>
        )}
        <div className="legal-intro">{intro}</div>
      </header>
      <nav className="legal-toc" aria-label="Seções do documento">
        <strong>Nesta página</strong>
        <ol>
          {sections.map((section) => (
            <li key={section.id}>
              <a href={`#${section.id}`}>{section.title}</a>
            </li>
          ))}
        </ol>
      </nav>
      {sections.map((section, index) => (
        <section key={section.id} id={section.id} className="legal-section">
          <h2>
            {index + 1}. {section.title}
          </h2>
          {section.body}
        </section>
      ))}
      <footer className="legal-footer">
        <Link to="/termos">Termos de Uso</Link> · <Link to="/privacidade">Política de Privacidade</Link> · Dúvidas:{' '}
        {C.contactEmail}
      </footer>
    </article>
  );
}

const termsSections: Section[] = [
  {
    id: 'aceite',
    title: 'Aceitação dos termos',
    body: (
      <>
        <p>
          Estes Termos de Uso regulam o acesso e o uso da plataforma {C.brand}, mantida por {C.legalName}, inscrita sob
          o nº {C.document}, com endereço em {C.address} (“{C.brand}”, “nós”).
        </p>
        <p>
          Ao criar uma conta, cadastrar um estabelecimento ou realizar um agendamento, você declara que leu, entendeu e
          concorda com estes Termos e com a <Link to="/privacidade">Política de Privacidade</Link>. Se não concordar,
          não utilize a plataforma.
        </p>
        <p>Para usar a plataforma é preciso ter 18 anos ou mais, ou estar assistido por um responsável legal.</p>
      </>
    ),
  },
  {
    id: 'servico',
    title: 'O que a Zelupia faz (e o que não faz)',
    body: (
      <>
        <p>
          A {C.brand} é uma plataforma de tecnologia que aproxima clientes e estabelecimentos de beleza e bem-estar
          (“Estabelecimentos”), permitindo consultar serviços, preços e horários e realizar agendamentos.
        </p>
        <ul>
          <li>
            A {C.brand} <strong>não presta</strong> os serviços anunciados. Cada serviço é oferecido e executado
            exclusivamente pelo Estabelecimento, que é o responsável por sua qualidade, segurança, higiene, licenças,
            alvarás, habilitações profissionais e cumprimento da legislação aplicável.
          </li>
          <li>
            A plataforma <strong>não processa pagamentos</strong>. Valores são combinados e pagos diretamente ao
            Estabelecimento, que é responsável pela emissão de documentos fiscais.
          </li>
          <li>
            Preços, descrições, fotos, durações e horários são informados pelos Estabelecimentos. Empregamos meios
            razoáveis para manter a plataforma correta, mas não garantimos a exatidão das informações prestadas por
            terceiros.
          </li>
        </ul>
      </>
    ),
  },
  {
    id: 'conta',
    title: 'Sua conta',
    body: (
      <ul>
        <li>Você deve fornecer informações verdadeiras, completas e atualizadas.</li>
        <li>
          Login e senha são pessoais e intransferíveis. Você é responsável pelas atividades realizadas com sua conta e
          deve nos avisar imediatamente em caso de uso não autorizado.
        </li>
        <li>Podemos solicitar confirmação de dados para prevenir fraudes.</li>
      </ul>
    ),
  },
  {
    id: 'agendamentos',
    title: 'Agendamentos, cancelamentos e faltas',
    body: (
      <>
        <p>
          O agendamento é um compromisso firmado entre cliente e Estabelecimento. A confirmação na plataforma indica que
          o horário foi reservado conforme a disponibilidade informada pelo Estabelecimento.
        </p>
        <ul>
          <li>
            Cancelamentos e remarcações online são aceitos até o prazo de antecedência definido por cada Estabelecimento
            e exibido antes da confirmação.
          </li>
          <li>
            O Estabelecimento pode cancelar um agendamento por motivo justificado, devendo avisar o cliente o quanto
            antes.
          </li>
          <li>
            Políticas de atraso, falta (“no-show”), reembolso e garantia do serviço são definidas pelo Estabelecimento,
            respeitado o Código de Defesa do Consumidor.
          </li>
        </ul>
      </>
    ),
  },
  {
    id: 'estabelecimentos',
    title: 'Regras para estabelecimentos',
    body: (
      <>
        <p>Ao cadastrar um Estabelecimento, o responsável declara e garante que:</p>
        <ul>
          <li>tem poderes para representar o negócio e aceitar estes Termos em nome dele;</li>
          <li>
            o negócio exerce atividade lícita e possui as licenças, alvarás e habilitações exigidas para os serviços
            anunciados;
          </li>
          <li>
            as informações cadastradas (nome, endereço, serviços, preços, durações, horários, fotos e textos) são
            verdadeiras, mantidas atualizadas e não violam direitos de terceiros, inclusive direitos autorais, de marca
            e de imagem;
          </li>
          <li>
            cumprirá os agendamentos confirmados e responderá integralmente perante os clientes pelos serviços
            prestados, inclusive por danos decorrentes deles;
          </li>
          <li>
            usará os dados pessoais dos clientes (como nome e telefone) somente para realizar o atendimento agendado, em
            conformidade com a Lei Geral de Proteção de Dados (LGPD), sem utilizá-los para outras finalidades, vendê-los
            ou compartilhá-los;
          </li>
          <li>
            manterá a {C.brand} indene de reclamações, ações judiciais, multas e despesas causadas por informações
            falsas, serviços prestados ou descumprimento destes Termos ou da lei por parte do Estabelecimento.
          </li>
        </ul>
        <p>
          O cadastro passa por análise e pode ser aprovado, recusado ou suspenso pela {C.brand}. Os dados do
          Estabelecimento aprovado são exibidos publicamente no catálogo, pois isso é parte essencial do serviço.
        </p>
        <p>
          <strong>Divulgação em canais de marketing (opcional):</strong> com autorização expressa do Estabelecimento, a{' '}
          {C.brand} poderá exibir nome comercial, logotipo, fotos, endereço comercial, serviços e preços em redes
          sociais, anúncios e outros canais de divulgação. A autorização pode ser retirada a qualquer momento no painel
          do Estabelecimento, sem prejuízo das divulgações já realizadas.
        </p>
      </>
    ),
  },
  {
    id: 'conduta',
    title: 'Condutas proibidas',
    body: (
      <>
        <p>É proibido, entre outras condutas:</p>
        <ul>
          <li>usar a plataforma para fins ilícitos, fraudulentos ou que violem direitos de terceiros;</li>
          <li>criar agendamentos falsos ou em massa, ou reservar horários sem intenção de comparecer;</li>
          <li>publicar conteúdo ofensivo, discriminatório, enganoso, sexual ou que viole a legislação;</li>
          <li>
            tentar acessar áreas restritas, contas de terceiros ou dados não autorizados, ou burlar mecanismos de
            segurança;
          </li>
          <li>coletar dados da plataforma por robôs, “scraping” ou meios automatizados sem autorização;</li>
          <li>prejudicar o funcionamento da plataforma, inclusive com vírus ou sobrecarga intencional.</li>
        </ul>
        <p>
          O descumprimento pode levar à remoção de conteúdo, suspensão ou exclusão da conta, sem prejuízo das medidas
          legais cabíveis.
        </p>
      </>
    ),
  },
  {
    id: 'propriedade',
    title: 'Propriedade intelectual',
    body: (
      <>
        <p>
          A marca {C.brand}, o logotipo, o layout, os textos e o software da plataforma pertencem à {C.brand} ou a seus
          licenciantes e não podem ser copiados ou utilizados sem autorização.
        </p>
        <p>
          O Estabelecimento continua titular do conteúdo que envia e concede à {C.brand} licença gratuita, não exclusiva
          e pelo tempo em que o conteúdo estiver na plataforma, para exibi-lo, reproduzi-lo e adaptá-lo (por exemplo,
          recortar imagens) com a finalidade de operar a plataforma.
        </p>
      </>
    ),
  },
  {
    id: 'responsabilidade',
    title: 'Limites de responsabilidade',
    body: (
      <>
        <p>
          A {C.brand} responde pelo funcionamento da plataforma nos termos da lei. Por atuar como intermediadora
          tecnológica, e na medida permitida pela legislação, a {C.brand} não se responsabiliza:
        </p>
        <ul>
          <li>pela execução, qualidade, resultado ou segurança dos serviços prestados pelos Estabelecimentos;</li>
          <li>por informações falsas ou desatualizadas inseridas por usuários ou Estabelecimentos;</li>
          <li>por negociações, pagamentos ou acordos feitos diretamente entre cliente e Estabelecimento;</li>
          <li>
            por indisponibilidades temporárias causadas por manutenção, falhas de internet, de fornecedores ou por caso
            fortuito e força maior.
          </li>
        </ul>
        <p>
          Nada nestes Termos afasta direitos garantidos ao consumidor pelo Código de Defesa do Consumidor (Lei
          8.078/1990).
        </p>
      </>
    ),
  },
  {
    id: 'suspensao',
    title: 'Suspensão e encerramento',
    body: (
      <p>
        Você pode encerrar sua conta a qualquer momento pelo contato abaixo. A {C.brand} pode suspender ou encerrar
        contas e cadastros que violem estes Termos ou a lei, ou mediante ordem de autoridade competente. Registros
        necessários ao cumprimento de obrigações legais serão mantidos pelo prazo exigido em lei, conforme a Política de
        Privacidade.
      </p>
    ),
  },
  {
    id: 'alteracoes',
    title: 'Alterações destes termos',
    body: (
      <p>
        Podemos atualizar estes Termos para refletir mudanças na plataforma ou na lei. Alterações relevantes serão
        comunicadas na plataforma e poderão exigir novo aceite. A versão e a data de atualização ficam indicadas no topo
        desta página.
      </p>
    ),
  },
  {
    id: 'lei',
    title: 'Lei aplicável e foro',
    body: (
      <>
        <p>
          Estes Termos são regidos pelas leis da República Federativa do Brasil, incluindo o Marco Civil da Internet
          (Lei 12.965/2014), a LGPD (Lei 13.709/2018) e o Código de Defesa do Consumidor.
        </p>
        <p>
          Para clientes consumidores, fica eleito o foro do seu domicílio. Para Estabelecimentos e demais relações não
          consumeristas, fica eleito o foro da comarca de {C.forumCity}. Antes de buscar o Judiciário, recomendamos o
          contato pelo e-mail {C.contactEmail} para tentativa de solução amigável.
        </p>
      </>
    ),
  },
];

const privacySections: Section[] = [
  {
    id: 'controlador',
    title: 'Quem trata seus dados',
    body: (
      <p>
        O controlador dos dados pessoais tratados na plataforma é {C.legalName} ({C.document}), com endereço em{' '}
        {C.address}. O encarregado pelo tratamento de dados pessoais (DPO) é {C.dpoName}, contato: {C.dpoEmail}.
      </p>
    ),
  },
  {
    id: 'dados',
    title: 'Quais dados coletamos',
    body: (
      <ul>
        <li>
          <strong>Cadastro:</strong> nome, e-mail, telefone (opcional) e senha (armazenada de forma criptografada, nunca
          em texto aberto).
        </li>
        <li>
          <strong>Agendamentos:</strong> estabelecimento, serviço, profissional, data, horário, valor informado e
          histórico de cancelamentos e remarcações.
        </li>
        <li>
          <strong>Estabelecimentos:</strong> nome comercial, endereço comercial, cidade, bairro, serviços, preços,
          horários, profissionais (nome de exibição e descrição) e dados de quem administra o cadastro.
        </li>
        <li>
          <strong>Registros técnicos:</strong> data e hora de acesso, endereço IP, registros de aceite destes documentos
          e de ações administrativas, para segurança e cumprimento do Marco Civil da Internet.
        </li>
      </ul>
    ),
  },
  {
    id: 'finalidades',
    title: 'Para que usamos e com qual base legal',
    body: (
      <ul>
        <li>
          Criar e manter sua conta e realizar agendamentos — <em>execução de contrato</em> (art. 7º, V, LGPD).
        </li>
        <li>
          Enviar e-mails necessários, como confirmação de conta e recuperação de senha — <em>execução de contrato</em>.
        </li>
        <li>
          Guardar registros de acesso e de aceite — <em>cumprimento de obrigação legal</em> (art. 7º, II) e{' '}
          <em>exercício regular de direitos</em> (art. 7º, VI).
        </li>
        <li>
          Prevenir fraudes, proteger a segurança da plataforma e melhorar o serviço — <em>legítimo interesse</em> (art.
          7º, IX), sempre respeitando seus direitos.
        </li>
        <li>
          Divulgar Estabelecimentos em canais de marketing — <em>consentimento</em> (art. 7º, I), que pode ser retirado
          a qualquer momento.
        </li>
      </ul>
    ),
  },
  {
    id: 'compartilhamento',
    title: 'Com quem compartilhamos',
    body: (
      <>
        <ul>
          <li>
            <strong>Estabelecimento agendado:</strong> recebe seu nome, telefone e os dados do agendamento, apenas para
            realizar o atendimento. Ele não tem acesso aos seus demais agendamentos.
          </li>
          <li>
            <strong>Fornecedores de tecnologia:</strong> provedores de hospedagem, banco de dados, autenticação e envio
            de e-mails, que tratam dados em nosso nome e sob contrato. Alguns podem estar fora do Brasil; nesses casos
            adotamos as salvaguardas previstas nos arts. 33 a 36 da LGPD.
          </li>
          <li>
            <strong>Autoridades:</strong> quando exigido por lei ou ordem judicial.
          </li>
        </ul>
        <p>
          <strong>Não vendemos seus dados pessoais.</strong>
        </p>
      </>
    ),
  },
  {
    id: 'retencao',
    title: 'Por quanto tempo guardamos',
    body: (
      <ul>
        <li>Dados da conta: enquanto ela estiver ativa.</li>
        <li>Registros de acesso à aplicação: no mínimo 6 meses, conforme o art. 15 do Marco Civil da Internet.</li>
        <li>
          Histórico de agendamentos e registros de aceite: pelo prazo necessário para cumprir obrigações legais e para
          defesa em eventuais processos (prazos prescricionais), sendo depois excluídos ou anonimizados.
        </li>
      </ul>
    ),
  },
  {
    id: 'direitos',
    title: 'Seus direitos',
    body: (
      <>
        <p>Conforme o art. 18 da LGPD, você pode solicitar a qualquer momento:</p>
        <ul>
          <li>confirmação de que tratamos seus dados e acesso a eles;</li>
          <li>
            correção de dados incompletos, inexatos ou desatualizados (nome e telefone podem ser editados no perfil);
          </li>
          <li>anonimização, bloqueio ou eliminação de dados desnecessários ou tratados em desconformidade;</li>
          <li>portabilidade dos dados;</li>
          <li>eliminação dos dados tratados com base no consentimento e revogação do consentimento;</li>
          <li>informação sobre com quem compartilhamos seus dados.</li>
        </ul>
        <p>
          Envie seu pedido para {C.dpoEmail}. Responderemos em até 15 dias. Você também pode apresentar reclamação à
          Autoridade Nacional de Proteção de Dados (ANPD).
        </p>
      </>
    ),
  },
  {
    id: 'seguranca',
    title: 'Segurança',
    body: (
      <p>
        Adotamos medidas técnicas e administrativas para proteger seus dados, como criptografia de senhas, conexão
        segura, controle de acesso por perfil e regras no banco de dados que impedem que um usuário veja dados de outro.
        Nenhum sistema é totalmente invulnerável; em caso de incidente de segurança relevante, comunicaremos os afetados
        e a ANPD, conforme a lei.
      </p>
    ),
  },
  {
    id: 'cookies',
    title: 'Cookies e armazenamento no navegador',
    body: (
      <p>
        Usamos o armazenamento do navegador apenas para funções essenciais: manter você conectado e lembrar a cidade
        escolhida. Não usamos cookies de publicidade nem rastreamento de terceiros. Caso isso mude, esta política será
        atualizada e, quando necessário, pediremos seu consentimento.
      </p>
    ),
  },
  {
    id: 'menores',
    title: 'Crianças e adolescentes',
    body: (
      <p>
        A plataforma é destinada a maiores de 18 anos. Agendamentos para menores devem ser feitos pelo responsável
        legal, em sua própria conta.
      </p>
    ),
  },
  {
    id: 'alteracoes-privacidade',
    title: 'Alterações desta política',
    body: (
      <p>
        Esta política pode ser atualizada. Mudanças relevantes serão comunicadas na plataforma, com indicação da nova
        versão e data no topo desta página.
      </p>
    ),
  },
];

export function TermsPage() {
  return (
    <LegalDocument
      icon={<FileText size={30} />}
      eyebrow="DOCUMENTO LEGAL"
      title="Termos de Uso"
      intro={
        <p>
          Regras para usar a {C.brand}: o que oferecemos, as responsabilidades de clientes e estabelecimentos e como
          resolvemos problemas.
        </p>
      }
      sections={termsSections}
    />
  );
}

export function PrivacyPage() {
  return (
    <LegalDocument
      icon={<ShieldCheck size={30} />}
      eyebrow="LGPD · LEI 13.709/2018"
      title="Política de Privacidade"
      intro={
        <p>
          Como a {C.brand} coleta, usa, compartilha e protege seus dados pessoais, e como você exerce seus direitos.
        </p>
      }
      sections={privacySections}
    />
  );
}
