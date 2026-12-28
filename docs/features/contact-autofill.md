## Fill forms from your Contacts card

- Edit › Fill Form from My Card (or `autofill.fromContacts` in ⌘T) fills the form you're on with
  your own card from Contacts: name, email, phone (the mobile number first), company and
  address. The first time, macOS asks whether Koru may read Contacts.
- Only empty fields you can see on screen are filled; what you typed stays. A field the page
  hides (see-through, off screen, tiny or under something else) is never filled, so a page can't
  get more of your card than it shows. Below the fold: scroll, then fill again. Menus for the country take its name or its
  two-letter code. Password, sign-in, search, payment and one-time-code fields are never touched.
- Koru reads the card each time you ask and stores nothing: no copy of the card, no form data,
  no credit cards. Agents can't run it.
- Fields are matched by the site's `autocomplete` attribute first, then by the words in the
  field's name, label and placeholder, in English. Forms inside embedded frames aren't filled yet.
