# Conventions

The README says how to run this app. This file says how to write for it: the
decisions that have been settled, and the reason each one was settled that way.

Reasoning for a *particular* change belongs in its commit message. What lands
here is only what outlives the change — the rules the next screen has to follow.
When a decision is overturned, rewrite the rule here in the same commit that
overturns it.

## Language

Every word on screen is French. Everything a developer types is English: class
names, routes, actions, columns, template names, locale keys, branch names,
commit messages, spec descriptions.

All copy lives in `config/locales/fr.yml` — there is one locale and no plan for
a second. Nothing user-visible is hardcoded in a template, not even a `·`
separator or an `aria-label`.

Translation keys are always written out in full:

```erb
<%= t("admin.families.index.title") %>   <%# yes %>
<%= t(".title") %>                       <%# no %>
```

Lazy lookup hides where a string lives: `t(".title")` only resolves once you
know which template you are in, and nothing finds it from the locale file end.
Full keys are greppable in both directions.

Example data in specs, factories and seeds is French too — `exemple.fr`
addresses, French first names. It keeps the fixtures reading like the real
guest list, accents and apostrophes included.

## Class names

Namespaced classes are declared with their full path, never with a nested
module:

```ruby
class Admin::FamilyForm < ApplicationForm   # yes
module Admin; class FamilyForm; end; end    # no
```

One line tells you what the class is called. Nesting also opens the enclosing
namespace for constant lookup, so an unqualified `Family` inside `module Admin`
can silently resolve to `Admin::Family` if one ever appears.

## Forms own the rules; models own almost nothing

Validations and normalization live on the form objects in `app/forms` — built
on [HyperActiveForm](https://github.com/Intrepidd/hyperactiveform) — rather than
on the model, with the single exception named below:

```ruby
class Admin::FamilyMemberForm < ApplicationForm
  proxy_for FamilyMember, :@family_member

  attribute :email
  after_assign_form_attributes :normalize

  validates :email, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_nil: true
end
```

The forms own the wording and the shape of a submission; the models own nothing
a console session or a seed script can trip over. The database still holds the
line underneath — `null: false` on the columns that must be there, a unique
index where uniqueness matters — so the data stays sound without the model
re-stating it.

A model therefore carries only: associations, constants (`AGE_GROUPS`,
`SEARCH_PREDICATE`), small predicates (`answered?`), scopes, and the Ransack
allowlists. No `normalizes`, no callbacks, and no `validates` — with one
exception.

Scopes belong here for the same reason the Ransack allowlist does: a scope is a
question put to the table, not a rule about a submission. Where a scope and a
predicate state the same rule — `Family.answered` in SQL for a count across the
table, `Family#answered?` in Ruby for a record whose members are already
loaded — keep the two next to each other, because nothing but proximity stops
them drifting apart.

**Uniqueness is the exception.** It lives on the model, because it is a
statement about the table rather than about one submission, and the database
already backs it with a unique index. A nullable unique column needs
`allow_nil: true` or every member without an address collides with the others,
and `case_sensitive: false`, because the model cannot normalize the value first.

Each form implements `setup` (read the record into attributes) and `perform`
(write them back, then save). A form over a model with no validations ends in
`save!` — a falsey return is unreachable, and a constraint violation raises
whichever call you use. A form over a model that *can* fail validation ends in
`save || add_errors_from(record)`, so the failure renders as a field error
instead of a 500: `Admin::FamilyMemberForm` is the one that does, because of the
uniqueness rule above. Controllers call `@form.submit(params)` and branch on the
result.

**A controller never calls `permit` for a form.** `assign_form_attributes` walks
the form's own `attribute` list and reads each one by name, so that list *is* the
allowlist — anything else in the params is never looked at. A `permit` beside it
is a second copy of the same list to keep in sync, and the two failing to agree
does not raise: an attribute the controller forgot is simply absent, which the
form reads as "not submitted" and resets to its default. A silent wipe, on save.
So a form's params method is the `require` and nothing else:

```ruby
    def family_member_params
      params.require(:family_member)
    end
```

Ransack is not a form, and `search_params` keeps its `permit` for a reason that
has nothing to do with allowlisting — `ransackable_attributes` on the model is
what decides which attributes may be searched, and Ransack accepts unpermitted
params happily. `params.permit(q: Family::SEARCH_PREDICATE)` is there because it
also drops a `q` that arrives as a bare string rather than a hash, which is what
a stale URL sends. Removing it trades a filtered search for a 500.

## The database

**No foreign keys.** Not on any of the app's own tables, not in any migration we
write. `dependent: :destroy` is what clears a family's members; a raw `DELETE`
would leave them behind, and that is accepted. Do not add `foreign_key: true`
to a migration, and do not "fix" `db/schema.rb` by adding one. (Solid Queue's
own `db/queue_schema.rb` keeps the keys Rails ships it with — it is generated,
not ours.)

The database is SQLite, one file per database under `storage/` — the app's own,
and in production one each for Solid Cache, Queue and Cable. A guest list of a
couple of hundred rows needs no server, and a file needs nothing beside the app
in development, in CI or on the Kamal host, where `storage/` is a volume.

Everything else leans on the database: `null: false` on columns that must be
present, unique indexes where uniqueness matters. A nullable unique column is
the idiom for "optional but unique" — SQLite allows many NULLs under one
index — which is why a blank email normalizes to `nil` rather than `""`.

A raw SQL aggregate comes back untyped: `max(updated_at)` through `pluck` is a
string on SQLite, not a time. A presenter that plucks one casts it back through
`type_for_attribute(...).deserialize`, so the templates never learn which
database they sit on.

Search is Ransack with an explicit `ransackable_attributes` allowlist on every
model, and the `i_cont` predicate rather than `cont`: `i_cont` lowercases both
sides, so "melch" finds "Melchior". SQLite's `LOWER` folds ASCII only, so an
accented capital — the "É" of "Élodie" — still only matches itself; that is
accepted for a guest list. The predicate itself is a model constant so the
controller, the view and the specs all name the same thing.

## Generated files

`db/schema.rb`, `db/cache_schema.rb`, `db/queue_schema.rb`, `db/cable_schema.rb`,
`Gemfile.lock` and `package-lock.json` are written by a tool and never by hand —
not even the schema's version line. Each changes only through the command that
owns it: `bin/rails db:migrate` or `db:rollback` for the schema, `bundle install`
(or `bundle update <gem> --conservative`) after editing the `Gemfile`,
`npm install` for the Herb tooling. If that command cannot run — it is not
allowed, it fails, the database is not there — stop and say so rather than
writing what its output would have been.

A hand-edited schema or lockfile looks exactly like a generated one, so nothing
catches the difference until the next real run rewrites it, or until production
installs a gem version the lockfile only claimed to resolve. `.claude/settings.json`
denies edits to these paths so an agent cannot take the shortcut.

## Presenters

A screen that reads rather than writes gets a plain object in `app/presenters`,
the way a screen that writes gets a form in `app/forms`:
`Admin::ResponseDashboardPresenter` loads what it needs once in `initialize`
and answers every figure the dashboard shows from memory. The controller
assigns one ivar; the templates ask it questions and lay the answers out.

The counting rules live there, not in the templates, because they are the part
worth testing — which guests a figure includes, how a percentage rounds, which
of two numbers a bar segment takes. A presenter returns numbers, strings and
small `Struct`s; it never returns markup.

## Controllers

Plain REST actions, one resource per controller, shallow nesting in the routes.
Members are their own resource with their own form rather than nested fields
inside the parent's.

`before_action` setters and `*_params` go in a `private` section, indented under
the keyword — Omakase RuboCop style:

```ruby
  private
    def set_family
      @family = Family.find(params[:id])
    end
```

Failed submissions `render :new, status: :unprocessable_content`. Successful
ones redirect with a `notice:` read from the locale file.

The admin area sits behind HTTP Basic in `Admin::BaseController`, compared with
`ActiveSupport::SecurityUtils.secure_compare`. Credentials come from
`config.x.admin` so each environment sets its own — development skips the check
entirely, test uses `admin`/`admin`, production reads `admin.username` and
`admin.password` from its own credentials file, `config/credentials/production.yml.enc`.
Its key, `config/credentials/production.key`, never enters git; Kamal sends it as
`RAILS_MASTER_KEY`. The shared `config/credentials.yml.enc` holds nothing production
reads.

## Views

Every partial declares strict locals on its first line:

```erb
<%# locals: (caption:, value:, emphasis: false) %>
```

Tailwind v4 with the design tokens from the "Mariage — prototype" canvas in the
`@theme` block of `app/assets/tailwind/application.css`. Use the token
(`text-ink-muted`, `border-rule-sage`, `font-display`) — never a raw hex in a
template. A one-off pixel value in brackets (`text-[15px]`) is fine; a one-off
colour is not.

Icons are ERB partials in `app/views/shared/icons`, rendered through the
`icon()` helper, so they inherit `currentColor` and can be sized at the call
site. No icon font, no sprite sheet, no inline SVG in a page template.

HTML+ERB is linted and formatted by [Herb](https://herb-tools.dev) — it sorts
the Tailwind classes and wraps at 120 columns, so write the markup and let
`npm run herb:format` settle the layout.

## Emails

Every email follows the "Email · modèle" artboard of the same canvas. The frame —
monogram, leaf ornament, card, footer — lives in `layouts/mailer.html.erb`, and a
message is composed from the pieces in `app/views/layouts/mailer/`: `title`,
`paragraph`, `button`, `note`. The inbox preview text goes in
`content_for :preheader`.

Mail templates are the one place a raw hex is allowed. A mail client loads no
stylesheet of ours and Gmail drops most `<style>`, so the tokens are copied as
inline `style=""` values, and the layout is tables rather than flex. The one
`<style>` block in the layout carries only the phone-width overrides, which
degrade to the desktop layout where it is stripped.

Images are PNGs under `app/assets/images/email/`, referenced through `image_url`
against `config.action_mailer.asset_host` — never an inline SVG, which Gmail
removes, and never the `icon()` partials.

`config.x.mail_reply_to` is one address, never a list. Production sends through
Brevo's SMTP relay, which rewrites `Reply-To` and keeps a single address: given
two, it turns the second into a display name for the first. Replies go to
the `mariage@` address, which forwards to both of the couple's inboxes.

## JavaScript

Hotwire only. Turbo frames for in-place updates (the families list refreshes
inside `families_results`), Stimulus for behaviour. No build step: import maps
and Propshaft serve the files as they are, and Node is only ever used for the
Herb linter and formatter.

A Stimulus controller stays small enough to read in one screen, declares its
`targets` and `values`, and cleans up after itself in `disconnect`.

## Specs

RSpec and FactoryBot. `spec/` mirrors `app/`.

The DSL is always called on its module — `RSpec.describe`, `FactoryBot.define`,
never the bare `describe` or `define` that the monkey-patched global syntax
allows. One line tells you which library you are reading.

**A `describe` block names a public method**, written the way you would call it:
`describe "#valid?"`, `describe "#submit"`, `describe ".ransack"`. The block is
then a statement about that method rather than about a feature, and anything
that does not fit under one is a sign the spec is testing something the object
does not actually expose.

A request spec names the endpoint, because routes are the public surface a
controller has — `describe "GET /admin/members/:id/edit"`,
`describe "POST /admin/families/:family_id/members"`. The path is written as the
route defines it, placeholders and all, not with an id substituted in.

**Each one names its subject**, so the examples read against a noun rather than
re-building the object every time:

```ruby
subject(:form) { described_class.new(family.family_members.build) }
```

A nested `context` that needs a different object redefines `subject` under the
same name, and the examples below it do not change.

**Set state up in `let`, do not `update!` your way to it.** A record created one
way and then corrected reads as two facts the example has to reconcile, and it
exercises a save the scenario never performs. Where one example needs a variant,
it goes in a `context` that overrides the `let` — `let(:params) { super().merge(...) }`
keeps the override to the part that differs.

Request specs over controller specs: they exercise routing, authentication and
rendering together. `assert_select` is kept for assertions about rendered copy —
it decodes entities, and the French copy is full of apostrophes that `include`
would have to match escaped. Assertions read against `I18n.t(...)`, never
against a literal French string.

Factories use sequences for anything unique and traits for the interesting
states (`:answered`, `:with_email`). The suite truncates before it runs, because
`bin/ci` seeds the test database and nothing else clears it.

## Observability

Better Stack, free tier: logs through `logtail-rails`, errors through
`sentry-ruby` pointed at a Better Stack DSN, uptime monitors and a heartbeat set up
in its dashboard. Production only — `config.logtail.enabled = false` in
development and test, `enabled_environments` on Sentry.

The secrets live in the production credentials file,
`config/credentials/production.yml.enc`, under `better_stack:` (`source_token`,
`ingesting_host`, `errors_dsn`, `heartbeat_url`), never in `.kamal/secrets`. Each
integration switches itself on only when its credential is present, so the app
boots without any of them — CI's `build` job has no master key, and a deploy can
go out before the dashboard has issued a token.

STDOUT stays a log destination beside Better Stack, so `kamal logs` keeps working.
It is added with the Logtail logger's own `broadcast_to`, never by wrapping both in
an `ActiveSupport::BroadcastLogger`: that one forwards `tagged` to every logger
that answers it, block included, and both do — so every block run under a log
tag ran once per logger. ActiveJob enqueues and performs inside
`logger.tagged("ActiveJob")`, and every job ran twice.
Sentry keeps `send_default_pii = false`: guest names and addresses do not leave
the app through an error report.

`HeartbeatJob`, scheduled in `config/recurring.yml`, pings Better Stack every
five minutes, so a dead Solid Queue — which sends the RSVP emails from inside
Puma, where the web uptime check cannot see it — raises an alert.

## Comments

The code carries no comments. The reasoning behind a change goes in the commit
message, where it stays attached to the diff that needs it and does not drift
out of date in place. A comment that survives is a sign the code should be
clearer or the name better.

The exception is a note marking something deliberately unfinished — the RSVP
gate is client-side until there is a guest list to query — which exists to stop
the next reader taking the placeholder for the real thing.

## Git

Branches are prefixed by the area they touch: `admin/families-crud`,
`pages/schedule`.

Commit messages are prose, not bullet lists, and explain *why* in enough detail
that the diff needs no comments. They are the project's decision log.

`main` takes no direct pushes. Every change arrives as a pull request with all
six GitHub Actions jobs green — `scan_ruby`, `scan_js`, `lint`, `lint_erb`,
`test`, `build`. Run `bin/ci` locally first; it runs the same steps.

One gotcha: `bin/ci`'s asset step ends with `assets:clobber assets:precompile`,
which leaves `app/assets/builds/tailwind.css` built for production. Restart
`bin/dev` afterwards or the next page you load will be styled by a stale
stylesheet.

Alexandre reviews and merges every pull request himself.
