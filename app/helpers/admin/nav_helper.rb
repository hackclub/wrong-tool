# The admin pages, in one list: the nav above each of them (admin/_nav) and the admin home (/admin) both read it.
# The ones with something waiting on an admin come first. Each says who it's for (`for:`), and you see the ones
# you can open: everything for an admin; the shop's pages for shop staff, and the review queues they work in.
module Admin::NavHelper
  def admin_pages
    every_admin_page.select do |page|
      case page[:for]
      when :shop then current_user.shop_staff?
      when :review then current_user.reviewer?
      when :fraud then current_user.fraud_reviewer?
      else current_user.admin?
      end
    end
  end

  def every_admin_page
    [
      { label: "Orders", path: admin_orders_path, for: :shop, about: "Consoles claimed with approved hours, to order and mark ordered with a tracking link." },
      { label: "Review", path: review_root_path, for: :review, about: "Every ship in full, to approve, ask for changes, reject or send on. Reviewers see it too." },
      { label: "Fraud check", path: review_root_path(queue: "fraud"), for: :fraud, about: "Every ship from when it's shipped, to score how much you trust it. Fraud reviewers see it too." },
      { label: "Extensions", path: admin_extensions_path, about: "Who's asked for more time to ship, and why." },
      { label: "Sellers", path: admin_seller_requests_path, for: :shop, about: "Who's asked for their console from another seller, to save on customs." },
      { label: "Projects", path: admin_projects_path, about: "Every project, searchable, and each in full." },
      { label: "People", path: admin_users_path, about: "Everyone who's signed in, and seeing the site as any of them." },
      { label: "Numbers", path: admin_metrics_path, about: "wrong tool's numbers, day by day." },
      { label: "Bandit", path: admin_nudges_path, about: "How Clippy's nudges are doing, and what the bandit's learned." },
      { label: "Blazer", path: "/admin/blazer", about: "SQL against the database." }
    ]
  end

  # What a count on the admin home means, for the page it's on.
  def admin_waiting_label(label)
    { "Orders" => "to order", "Review" => "to review", "Fraud check" => "to check" }.fetch(label, "waiting")
  end
end
