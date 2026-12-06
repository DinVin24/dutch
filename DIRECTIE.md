# Fișa de direcție — atelierul 1

> **Inginerie Software 2026–27** · temă opțională, nu se notează.
> Atelierul 1 (S5, 26–30 oct) confirmă direcția în care vă duceți proiectul. Echipele care vin cu fișa au o discuție mai scurtă și mai precisă.
>
> **Cum:** copiați fișierul în rădăcina repo-ului ca `DIRECTIE.md`, completați-l și faceți commit înainte de slotul vostru de atelier. Veniți la atelier cu el în repo.
> **Atelierul:** vom posta un calendar; fiecare echipă își rezervă slotul în intervalul de 4 ore, cu Rareș și Petru.
> **Lungime:** cel mult două pagini. Puncte scurte, nu eseuri.
> **Când:** secțiunile 1–6 după cursul 2 (S3); secțiunile 7–8 după cursul 3 (S4).
> **AI:** permis și declarat (în mesajul de commit), ca la orice livrabil. La atelier, fiecare membru trebuie să poată explica orice rând de aici.
>
> Indicațiile sunt comentarii `<!-- ... -->`: nu apar pe GitHub, le puteți lăsa sau șterge.

| | |
|---|---|
| **Echipa** | Maestrii Sigma |
| **Membri** | Emanuel Șoltuzu, Alexandru Telejman, Teodora Simionov, Vlad Preotesoiu, Emilian Vatavu |
| **Repo** | https://github.com/DinVin24/dutch/ |

---

## 1. De ce nu poate fi continuat proiectul la MDS

- Ce am incercat concret:
  - sa intelegem codebase-ul
  - sa intelegem arhitectura componentelor ce alcatuiesc sistemul din spatele jocului
  - sa restituim functionalitatea multiplayer a jocului
- Ce a iesit:
  - jocul singleplayer este functional
  - integrarea agentilor rulati local este in continuare functionala (si asigurata cu un caz explicit de fallback)
- Ce anume nu merge:
  - mediul de dezvoltare (game engine-ul Godot) este complet extraterestru pentru dezvoltatorii jocului
  - vechiul server pe care am hostat nu mai este valabil
  - pasii de setup pentru server nu sunt deloc clari
  - nu suntem de acord sa licentiem jocul ca proiect open source (am facut repo-ul public ca sa il puteti vedea, dar vrem sa il pastram privat)
- De ce reparatia ar costa mai mult decat un semestru:
  - jocul a fost facut in totalitate folosind agentic AI (Antigravity, Codex) cu interventie minima din partea noastra
  - acest lucru nu doar ca ne-a fost permis, dar si incurajat (am luat nota 11 pe acest proiect la materia MDS, in care nu am scris o singura linie de cod)
  - invatarea engine-ului Godot pentru a acumula toate cunostiintele necesare pentru intelegerea proiectului ar lua mai mult decat un semestru
  - niciunul dintre noi nu avem experienta hands-on cu dezvoltarea jocurilor, in sensul de a interactiona cu editorul
  - serverul nu mai stim cum l-am facut sa mearga, si documentatia este foarte vaga
  - (adaugare la punctul anterior) noul nostru proiect ar folosi Vercel, ceea ce ne permite sa ne concentram mai mult la implementarea aplicatiei si mai putin la hostare

## Proiectul pe care vrem sa-l facem la inginerie software

## 1. Ce e?

- o aplicatie web pentru exersarea subiectelor de examen ale examenelor pentru certificarile de engleza Cambridge
- permite simulari infinite si corectarea automata a acestora, cu materiale utile pentru autodidacti
- afiseaza statistici referitoare la predictia nivelului de engleza al utilizatorului si la progresul efectuat pe parcursul exersarii
- ofera exersarea probelor de listening si speaking, cu precizarea ca acestea pot avea imperfectiuni (aceste functionalitati, credem noi ca, se pot realiza numai cu unelte bazate pe AI, nu doar generativ ci si text-to-speech, recunoastere de text)


**Ce nu e:**


- un tutore/profesor pentru invatarea conceptelor de aplicat la examen
- un substitut bun pentru inscrierea la un curs real
- o platforma afiliata cu Cambridge Assessment
- un proces de evaluare care garanteaza rezultatele obtinute
- o sursa de materiale verificata din punct de vedere profesional


## 2. Pentru cine?

- pentru copii, adolescenti si adulti de orice varsta care vor sa obtina o certificare recunoscuta la nivel international in limba engleza
- pentru cei care vor sa se familiarizeze cu formatul examenelor Cambridge si particularitati ale acestuia pentru a putea obtine nota cat mai mare
- pentru cei care au probleme cu gasirea resurselor online sau a cartilor, fie platite sau gratis
- pentru cei care sunt dispusi sa inlocuiasca corectura unui tutore/profesor cu una realizata de AI (in sens de procesarea limbajului natural)
- pentru cei care nu au problema cu incertitudinea care vine din corectarea simularilor realizata de altcineva inafara de Cambridge Assessment
- pentru cei care cred ca procesul de invatare traditional pentru aceste examene este ineficient

## 3. De ce?

- metodele de exersare pentru examenele de limbi straine la momentul actual sunt foarte demodate, ineficiente si nu functioneaza la potential maxim
- aplicatii gen duolingo, babbel, s.a.m.d. nu ajuta cam deloc din acest punct de vedere, mai ales la probele de speaking si writing (unde coezivitatea si coerenta in scriere si vorbire conteaza)
- credem ca exersarea examenelor de limbi straine trebuie sa fie mai accesibila, mai deschisa si mai valabila din punct de vedere al simularilor si materialelor pentru cei interesati
- incercam sa oferim o varianta mult mai buna decat exersarea in stil traditional folosind carti, din moment ce tehnologia (mai ales AI) poate sa genereze simulari si corecturi intr-un timp extrem de scurt
- limitarea vrem sa tina de cat de mult poate utilizatorul sa invete la orice moment, si incercam sa nu mai depinda de nimic altceva

## 4. De unde pornim?

- de la zero, cu precizarea ca vom folosi un framework pentru dezvoltarea aplicatiilor web cu care suntem familiarizati
- acest framework (Django) ne-a fost predat la facultate, deci asigura familiaritatea noastra
- unii au lucrat mai mult cu Django decat altii (ne referim la cei din echipa), dar consideram ca ne putem adapta usor la partile noastre de proiect
- avem inspiratie de la platforma Inspera pe care o foloseste Cambridge pentru examenul digital [care se poate folosi pentru a da 2 simulari per nivel, la ei pe site](https://ceq.inspera.com/player/?assessmentRunId=539247015&context=exam)

## 5. Ce o sa avem functional pana la atelierul 2
- un homepage prezentabil, care descrie serviciul
- materiale dedicate si tips&tricks pentru fiecare nivel de limba engleza, ordonate dupa probe
- sesiuni interactive pentru simularea examenelor in stil cat mai apropiat de simularile digitale valabile pe site-ul Cambridge (imitarea sistemului Inspera, avand in vedere problemele de copyright)
- sugestii in timp real (hints) in caz ca utilizatorul se blocheaza
- statistici per utilizator care calculeaza performanta (nivelul prezis, puncte forte, puncte slabe, sugestii pentru materiale de recitit si probe de exersat)

### Obiectivele

1. sa stabilim fiecare ce rol are in echipa (cine lucreaza la frontend si la backend, si la ce aspecte din acestea)
2. sa decidem daca este un produs platit, sau daca putem gasi alt revenue model care nu consta in paywall
3. sa punem bazele proiectului
  - crearea paginilor site-ului
  - implementarea sesiunii interactive de simulare la nivel de prototip
  - gasirea si testarea variantelor posibile pentru partile proiectului ce presupun servicii externe (mai ales AI)
4. proiectarea unei baze de date eficiente si potrivite pentru aplicatia web
5. integrarea unui sistem de autentificare
6. formularea modelelor de predictie a nivelului de limba engleza si implementarea acestora
7. finisarea sistemului pentru sesiunea de simulare
8. realizarea materialelor suport descrise la capitolul 5
9. doua abordari: hostarea proiectului pe un server, cu integrarea tuturor compontentelor prin dockerizare, sau folosirea SaaS-urilor pentru a ne usura viata (sau o combinatie din ambele)

### Resursele

- avem experienta cu framework-ul Django
- avem experienta cu:
  - administrarea sistemelor Linux
  - administrarea bazelor de date
  - UI/UX design
- toti suntem vorbitori fluenti de limba engleza, insa nu profesori
- avem agentic AI pentru sugestii bune legate de arhitectura, code review, code completion unde e nevoie de scriere repetitiva de cod sau reformatare
- avem calculatoare performante (laptopuri si PC-uri de gaming), care pot rula AI local fara probleme (astfel, avem resurse computationale pentru AI-ul din backend-ul site-ului)

### Riscurile

- nu vom gasi solutii la anumite probleme care vor aparea pana la al doilea atelier, si drept urmare nu vom avea un proiect complet
- este (foarte putin) probabil sa ne apucam de task-urile noastre pe ultima suta de metri
- putem avea conflicte de interes cand vine vorba de design si monetizarea produsului

## 6. Intrebari pentru atelier

- In ce mod afecteaza nota finala commit-urile care au fost scrise de AI? (chiar daca noi le intelegem si le putem explica)
- Am inteles ca proiectul de la MDS trebuie sa aiba o licenta open-source. Cum procedam daca nu suntem de acord sa lansam proiectul cu o astfel de licenta? La materia MDS nu s-a impus acest criteriu.
- Cu licenta open-source avem voie sa folosim aplicatii externe de hostat? (precum Vercel si Supabase/Neon)
