# Someone signed in with Hack Club Auth. hca_id is their HCA subject (ident!…); everything else is copied
# from HCA's claims each time they sign in, so it stays current.
class User < ApplicationRecord
  include Streakable

  has_one :project, dependent: :destroy
  has_many :nudges, dependent: :destroy

  # Linking Hackatime gives us their Hackatime ID and a token that reads their projects and hours.
  encrypts :hackatime_access_token
  # Where to post things, from Hack Club Auth (its address claim): street_address, locality, region, postal_code and
  # country. Encrypted, and only for sending prizes and a ship's submission.
  ADDRESS_FIELDS = %w[street_address locality region postal_code country].freeze
  serialize :address, coder: JSON
  encrypts :address
  # And their phone and birthdate ("2010-04-01"), from the phone and birthdate scopes, for a ship's submission.
  encrypts :phone_number, :birthdate

  validates :hca_id, presence: true, uniqueness: true
  validates :hackatime_uid, uniqueness: { message: "is already linked to someone else here" }, allow_nil: true

  # Streak days run 2am to 2am local, so they're counted again in the new timezone.
  after_update_commit :refresh_streak!, if: -> { saved_change_to_timezone? && project&.tracking? }

  # Your picture: an animal on a colour, like Google Sheets' anonymous animals, picked from your Hack Club ID so it's
  # always the same one. (Silhouettes from Microsoft's Fluent Emoji, MIT: app/assets/images/animals.)
  ANIMALS = %w[fox cat dog panda koala tiger frog owl penguin rabbit hamster otter sloth raccoon turtle octopus hedgehog
               llama chipmunk beaver duck whale unicorn sauropod].freeze
  AVATAR_COLORS = %w[#ec3750 #1a73e8 #1e7b45 #b06000 #8430ce #00796b #c62828 #3949ab #e8710a #d01884 #0b8043 #5f6368].freeze

  def animal
    ANIMALS[avatar_seed % ANIMALS.size]
  end

  # What everyone else sees you as: your Slack display name, or your animal ("Anonymous Fox") if you don't have one.
  # Your real name is never shown to anyone but you (and admins).
  def public_name
    slack_display_name.presence || "Anonymous #{animal.capitalize}"
  end

  def avatar_color
    AVATAR_COLORS[avatar_seed / ANIMALS.size % AVATAR_COLORS.size]
  end

  def hackatime_linked?
    hackatime_uid.present? && hackatime_access_token.present?
  end

  # What Hackatime makes of their hours, from when they linked and from the last time a ship of theirs was gathered
  # evidence for (Hackatime.trust, ShipEvidence). Reviewers see it; they never do.
  def note_hackatime_trust!(level)
    update_columns(hackatime_trust_level: level.presence, hackatime_trust_checked_at: Time.current) if persisted?
  end

  def hackatime_untrusted? = hackatime_trust_level == Hackatime::TRUST_UNTRUSTED
  def hackatime_suspect? = hackatime_trust_level == Hackatime::TRUST_SUSPECT

  # Your timezone (IANA, like "America/New_York"), from your browser whenever it says something different, so it
  # follows you when you travel. Anything that isn't a real timezone is ignored.
  def remember_timezone(name)
    name = TZInfo::Timezone.get(name.to_s).identifier
    update!(timezone: name) unless timezone == name
  rescue TZInfo::InvalidTimezoneIdentifier
    nil
  end

  # Where you are, for anything that goes by your calendar day (the deadline): your browser's timezone, or UTC until
  # it's said.
  def time_zone
    ActiveSupport::TimeZone[timezone.presence || "UTC"]
  end

  def local_date(now = Time.current)
    now.in_time_zone(time_zone).to_date
  end

  # "stop these messages" in one of Clippy's DMs (that nudge counts against what it said), and changing your mind.
  def mute_slack!(nudge)
    transaction do
      update!(slack_muted_at: Time.current) unless slack_muted_at
      nudge.update!(opted_out_at: Time.current) unless nudge.opted_out_at
    end
  end

  def unmute_slack!(nudge)
    transaction do
      update!(slack_muted_at: nil)
      nudge.update!(opted_out_at: nil)
    end
  end

  # Clippy DMed you just now (or is about to: a queued one notes it as it's queued, so a cheer queued the same moment
  # waits for it). Everything he sends keeps this, so his messages are spaced out (Nudge::MESSAGE_GAP).
  def slack_dmed!(at = Time.current)
    update_column(:slack_dmed_at, at) if slack_dmed_at.nil? || at > slack_dmed_at
  end

  def admin?
    Rails.env.development? || listed_admin?
  end

  # What someone can do besides what everyone can, short of being an admin (who can do everything): reviewers decide
  # ships, fraud reviewers check they're real, and shop staff order what's claimed and decide on other sellers
  # (/admin/orders, /admin/seller_requests). An admin gives these on the People page. They're kept in review_roles,
  # which holds every one of them.
  ROLES = { "reviewer" => "Reviewer", "fraud" => "Fraud", "shop" => "Shop" }.freeze
  REVIEW_ROLES = %w[reviewer fraud].freeze

  scope :shop_staff, -> { where("'shop' = ANY(review_roles)") }

  def reviewer? = admin? || review_roles.include?("reviewer")
  def fraud_reviewer? = admin? || review_roles.include?("fraud")
  def review_staff? = reviewer? || fraud_reviewer?
  def shop_staff? = admin? || review_roles.include?("shop")

  # Who hears on Slack when someone claims a console or asks for another seller: the admins and shop staff.
  def self.shop_slack_ids
    (Rails.configuration.x.admin_slack_ids + shop_staff.where.not(slack_id: [ nil, "" ]).pluck(:slack_id)).uniq
  end

  # Nobody reviews their own ship, unless they're an admin.
  def may_review?(ship)
    admin? || (review_staff? && ship.project.user_id != id)
  end

  # On the list of admins (config/initializers), rather than an admin because it's development.
  def listed_admin?
    slack_id.present? && Rails.configuration.x.admin_slack_ids.include?(slack_id)
  end

  # Whether an admin can see the site as you (Admin::ImpersonationsController): not themselves, not another admin.
  def impersonable_by?(admin)
    admin.present? && admin != self && !listed_admin?
  end

  # Name, email, Slack (display name or ID) or Hack Club ID, any part of it, for the admin's list of users.
  def self.search(query)
    pattern = "%#{sanitize_sql_like(query)}%"
    where("name ILIKE :q OR email ILIKE :q OR slack_display_name ILIKE :q OR slack_id ILIKE :q OR hca_id ILIKE :q", q: pattern)
  end

  # Used by posthog-rails to associate automatic exception reports with this user. Outside production it's
  # prefixed, since development's user 1 isn't production's (they share a PostHog project).
  def posthog_distinct_id
    Rails.env.production? ? id.to_s : "#{Rails.env}-#{id}"
  end

  # Profile data belongs to the PostHog person, rather than event properties.
  def posthog_properties
    {
      email: email,
      name: name,
      verification_status: verification_status,
      ysws_eligible: ysws_eligible,
      timezone: timezone
    }
  end

  def self.from_omniauth(auth)
    claims = auth.extra.raw_info.to_h.with_indifferent_access
    find_or_initialize_by(hca_id: auth.uid).tap do |user|
      user.update!(
        email: auth.info.email,
        name: auth.info.name,
        first_name: auth.info.first_name,
        slack_id: claims[:slack_id],
        verification_status: claims[:verification_status],
        ysws_eligible: claims[:ysws_eligible] || false,
        # Kept if this sign-in didn't share one (from before the scope, or a community-app sign-in).
        address: address_from(claims[:address]) || user.address,
        phone_number: claims[:phone_number].presence || user.phone_number,
        birthdate: claims[:birthdate].presence || user.birthdate
      )
    end
  end

  # The address claim as we keep it: its fields, as strings, blanks dropped. Nil if there's nothing to it.
  def self.address_from(claim)
    claim = JSON.parse(claim) if claim.is_a?(String)
    claim.to_h.stringify_keys.slice(*ADDRESS_FIELDS).transform_values { |value| value.to_s.strip }.compact_blank.presence
  rescue JSON::ParserError
    nil
  end

  # We don't have their address (they signed in before we asked, or didn't share it): shipping and buying wait for it.
  def needs_address?
    address.blank?
  end

  # Their address, a line each: "1 Hack Ln\nShelburne, VT 05482\nUS".
  def address_lines(fields = address)
    return if fields.blank?

    [ fields["street_address"], [ fields["locality"], [ fields["region"], fields["postal_code"] ].compact_blank.join(" ") ].compact_blank.join(", "),
      fields["country"] ].compact_blank.join("\n")
  end

  private
    def avatar_seed
      @avatar_seed ||= Digest::SHA256.hexdigest(hca_id.to_s).first(12).to_i(16)
    end
end
