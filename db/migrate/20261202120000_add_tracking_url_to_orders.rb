class AddTrackingUrlToOrders < ActiveRecord::Migration[8.1]
  def change
    add_column :orders, :tracking_url, :string
  end
end
