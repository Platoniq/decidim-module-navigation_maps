# frozen_string_literal: true

module Decidim
  module NavigationMaps
    # This command creates or updates the blueprints for the organization and
    # content block.
    class SaveBlueprints < Decidim::Command
      # Creates a blueprint.
      #
      # forms - The form with the data.
      def initialize(forms)
        @forms = forms
        @blueprints = forms.blueprints || {}
      end

      # Executes the command. Broadcasts these events:
      #
      # - :ok when everything is valid
      # - :invalid if a blueprint or an area could not be saved. Nothing is
      #   saved then: all the blueprints and areas are saved in one transaction.
      #
      # Returns nothing.
      def call
        transaction do
          @blueprints.each do |form|
            next if form.invalid?

            initialize_blueprint(form)
            if form.remove
              destroy_blueprint!(form)
            else
              update_blueprint!(form)
              if form.blueprint
                save_areas(form.blueprint)
                destroy_areas_except(form.blueprint.keys)
              end
            end
          end
        end

        broadcast(:ok)
      rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotSaved, ActiveRecord::RecordNotDestroyed
        broadcast(:invalid)
      end

      private

      attr_reader :forms

      def initialize_blueprint(form)
        # scoped to the current organization of the forms
        @blueprint = Blueprint.where(organization: @forms.current_organization).find_or_initialize_by(id: form.id) do |blueprint| # rubocop:disable Decidim/OrganizationScopedFinder
          blueprint.content_block = content_block
        end
      end

      def update_blueprint!(form)
        @blueprint.image = form.image if form.image.present?
        @blueprint.title = form.title
        @blueprint.height = form.height
        @blueprint.description = form.description
        @blueprint.save!
      end

      def destroy_blueprint!(form)
        @blueprint.destroy! if form.id
      end

      def destroy_areas_except(except)
        @blueprint.areas.where.not(area_id: except).destroy_all
      end

      def content_block
        # already filtered by the current organization
        Decidim::ContentBlock.where(organization: @forms.current_organization, manifest_name: :navigation_map) # rubocop:disable Decidim/OrganizationScopedFinder
                             .find_by(id: @forms.content_block_id)
      end

      def save_areas(blueprint)
        blueprint.each do |key, area|
          a = @blueprint.areas.find_or_initialize_by(area_id: key)
          a.area = area[:geometry]
          a.area_type = area[:type]
          a.save!
        end
      end
    end
  end
end
